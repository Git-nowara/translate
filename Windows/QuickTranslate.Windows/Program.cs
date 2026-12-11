using System.Net;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows.Forms;

namespace QuickTranslate.Windows;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        using var app = new TrayApplicationContext();
        Application.Run(app);
    }
}

internal sealed class TrayApplicationContext : ApplicationContext
{
    private readonly NotifyIcon _tray;
    private readonly HotkeyWindow _hotkeyWindow;
    private readonly TranslationClient _translator = new();

    public TrayApplicationContext()
    {
        var menu = new ContextMenuStrip();
        menu.Items.Add("翻译选中文字  (Alt + E)", null, async (_, _) => await TranslateSelectionAsync());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("快捷键：Alt + E", null, (_, _) => ShowMessage("先选中文字，再按 Alt + E。译文会替换选区。"));
        menu.Items.Add("退出 QuickTranslate", null, (_, _) => ExitThread());

        _tray = new NotifyIcon
        {
            Text = "QuickTranslate",
            Icon = SystemIcons.Information,
            ContextMenuStrip = menu,
            Visible = true
        };
        _tray.DoubleClick += async (_, _) => await TranslateSelectionAsync();

        _hotkeyWindow = new HotkeyWindow();
        _hotkeyWindow.HotkeyPressed += async (_, _) => await TranslateSelectionAsync();
        if (!_hotkeyWindow.Register(1, HotkeyWindow.ModAlt, (uint)Keys.E))
            ShowMessage("快捷键 Alt + E 注册失败，可能已被其他软件占用。可从托盘菜单手动触发翻译。");
    }

    private async Task TranslateSelectionAsync()
    {
        try
        {
            var originalClipboard = Clipboard.GetDataObject();
            var before = Clipboard.GetText();
            HotkeyWindow.SendChord(HotkeyWindow.VK_CONTROL, HotkeyWindow.VK_C);

            string selected = "";
            for (var i = 0; i < 12; i++)
            {
                await Task.Delay(35);
                if (Clipboard.ContainsText())
                {
                    var current = Clipboard.GetText();
                    if (!string.Equals(current, before, StringComparison.Ordinal))
                    {
                        selected = current;
                        break;
                    }
                }
            }

            if (string.IsNullOrWhiteSpace(selected))
            {
                RestoreClipboard(originalClipboard);
                ShowMessage("没有检测到选中文字。请先选中一段文字。");
                return;
            }

            var translated = await _translator.TranslateAsync(selected);
            Clipboard.SetText(translated);
            HotkeyWindow.SendChord(HotkeyWindow.VK_CONTROL, HotkeyWindow.VK_V);
            await Task.Delay(350);
            RestoreClipboard(originalClipboard);
            ShowMessage("翻译完成");
        }
        catch (Exception ex)
        {
            ShowMessage("翻译失败：" + ex.Message);
        }
    }

    private static void RestoreClipboard(IDataObject? data)
    {
        try
        {
            if (data is not null) Clipboard.SetDataObject(data, true);
        }
        catch { /* Clipboard ownership can change while another app is active. */ }
    }

    private void ShowMessage(string message) =>
        _tray.ShowBalloonTip(2200, "QuickTranslate", message, ToolTipIcon.Info);

    protected override void ExitThreadCore()
    {
        _hotkeyWindow.Dispose();
        _tray.Visible = false;
        _tray.Dispose();
        _translator.Dispose();
        base.ExitThreadCore();
    }
}

internal sealed class HotkeyWindow : NativeWindow, IDisposable
{
    private const int WmHotkey = 0x0312;
    public const uint ModAlt = 0x0001;
    public const uint VkControl = 0x11;
    public const uint VK_CONTROL = 0x11;
    public const uint VK_C = 0x43;
    public const uint VK_V = 0x56;
    private const uint KeyeventfKeyup = 0x0002;

    public event EventHandler? HotkeyPressed;

    public HotkeyWindow() => CreateHandle(new CreateParams());

    public bool Register(int id, uint modifiers, uint key) =>
        RegisterHotKey(Handle, id, modifiers | 0x4000 /* MOD_NOREPEAT */, key);

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WmHotkey) HotkeyPressed?.Invoke(this, EventArgs.Empty);
        base.WndProc(ref m);
    }

    public static void SendChord(uint modifier, uint key)
    {
        keybd_event((byte)modifier, 0, 0, UIntPtr.Zero);
        keybd_event((byte)key, 0, 0, UIntPtr.Zero);
        keybd_event((byte)key, 0, KeyeventfKeyup, UIntPtr.Zero);
        keybd_event((byte)modifier, 0, KeyeventfKeyup, UIntPtr.Zero);
    }

    public void Dispose()
    {
        UnregisterHotKey(Handle, 1);
        DestroyHandle();
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
}

internal sealed class TranslationClient : IDisposable
{
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(8) };

    public async Task<string> TranslateAsync(string text)
    {
        var target = text.Any(c => c is >= '\u3400' and <= '\u9fff') ? "en" : "zh-CN";
        var clients5 = "https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl="
            + target + "&q=" + Uri.EscapeDataString(text);

        try
        {
            using var response = await _http.GetAsync(clients5);
            response.EnsureSuccessStatusCode();
            using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var chunks = new List<string>();
            foreach (var item in json.RootElement.EnumerateArray())
            {
                if (item.ValueKind == JsonValueKind.Array && item.GetArrayLength() > 0
                    && item[0].ValueKind == JsonValueKind.String)
                    chunks.Add(item[0].GetString() ?? "");
                else if (item.ValueKind == JsonValueKind.String)
                    chunks.Add(item.GetString() ?? "");
            }
            var result = string.Join("\n", chunks).Trim();
            if (result.Length > 0) return WebUtility.HtmlDecode(result);
        }
        catch { /* Try the public gtx endpoint below. */ }

        var fallback = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl="
            + target + "&dt=t&q=" + Uri.EscapeDataString(text);
        using var fallbackResponse = await _http.GetAsync(fallback);
        fallbackResponse.EnsureSuccessStatusCode();
        using var fallbackJson = JsonDocument.Parse(await fallbackResponse.Content.ReadAsStringAsync());
        var segments = fallbackJson.RootElement[0].EnumerateArray()
            .Where(x => x.ValueKind == JsonValueKind.Array && x.GetArrayLength() > 0)
            .Select(x => x[0].GetString() ?? "");
        var translated = string.Concat(segments).Trim();
        if (translated.Length == 0) throw new InvalidOperationException("翻译服务没有返回结果。");
        return WebUtility.HtmlDecode(translated);
    }

    public void Dispose() => _http.Dispose();
}
