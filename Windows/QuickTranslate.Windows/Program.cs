using System.Net;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Reflection;
using Tesseract;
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
        menu.Items.Add("截图 OCR 翻译  (Alt + R)", null, async (_, _) => await CaptureOcrAndTranslateAsync());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("检查更新并安装", null, async (_, _) => await UpdateClient.CheckAndInstallAsync(_tray!));
        menu.Items.Add("快捷键：Alt + E / Alt + R", null, (_, _) => ShowMessage("Alt + E：划词翻译；Alt + R：框选截图 OCR 翻译。"));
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
        _hotkeyWindow.OcrHotkeyPressed += async (_, _) => await CaptureOcrAndTranslateAsync();
        if (!_hotkeyWindow.Register(1, HotkeyWindow.ModAlt, (uint)Keys.E))
            ShowMessage("快捷键 Alt + E 注册失败，可能已被其他软件占用。");
        if (!_hotkeyWindow.Register(2, HotkeyWindow.ModAlt, (uint)Keys.R))
            ShowMessage("快捷键 Alt + R 注册失败，截图 OCR 仍可从托盘菜单启动。");
    }

    private async Task TranslateSelectionAsync()
    {
        IDataObject? originalClipboard = null;
        var clipboardSnapshotTaken = false;
        try
        {
            var targetWindow = HotkeyWindow.GetForegroundWindowHandle();
            originalClipboard = Clipboard.GetDataObject();
            clipboardSnapshotTaken = true;
            var initialSequence = HotkeyWindow.GetClipboardSequenceNumber();
            HotkeyWindow.SendChord(HotkeyWindow.VK_CONTROL, HotkeyWindow.VK_C);

            string selected = "";
            for (var i = 0; i < 14; i++)
            {
                await Task.Delay(25);
                if (HotkeyWindow.GetClipboardSequenceNumber() != initialSequence && Clipboard.ContainsText())
                {
                    selected = Clipboard.GetText();
                    break;
                }
            }

            if (string.IsNullOrWhiteSpace(selected))
            {
                ShowMessage("没有检测到选中文字。请先选中一段文字。");
                return;
            }

            var translated = await _translator.TranslateAsync(selected);
            if (HotkeyWindow.GetForegroundWindowHandle() != targetWindow)
            {
                ShowMessage("翻译已完成，但当前窗口已变化。为避免粘贴到错误位置，译文已放入剪贴板。");
                Clipboard.SetText(translated);
                clipboardSnapshotTaken = false;
                return;
            }

            Clipboard.SetText(translated);
            HotkeyWindow.SendChord(HotkeyWindow.VK_CONTROL, HotkeyWindow.VK_V);
            await Task.Delay(300);
            ShowMessage("翻译完成");
        }
        catch (Exception ex)
        {
            ShowMessage("翻译失败：" + ex.Message);
        }
        finally
        {
            if (clipboardSnapshotTaken) RestoreClipboard(originalClipboard);
        }
    }


    private async Task CaptureOcrAndTranslateAsync()
    {
        try
        {
            using var overlay = new RegionCaptureForm();
            var region = overlay.CaptureRegion();
            if (region is null || region.Value.Width < 8 || region.Value.Height < 8) return;
            using var bitmap = new Bitmap(region.Value.Width, region.Value.Height);
            using (var graphics = Graphics.FromImage(bitmap))
                graphics.CopyFromScreen(region.Value.Location, Point.Empty, region.Value.Size);

            var tessdata = Path.Combine(AppContext.BaseDirectory, "tessdata");
            if (!File.Exists(Path.Combine(tessdata, "eng.traineddata")) ||
                !File.Exists(Path.Combine(tessdata, "chi_sim.traineddata")))
            {
                ShowMessage("OCR 语言文件缺失，请重新下载完整 Windows 发布包。");
                return;
            }

            string recognized = "";
            await Task.Run(() =>
            {
                using var engine = new TesseractEngine(tessdata, "eng+chi_sim", EngineMode.LstmOnly);
                using var stream = new MemoryStream();
                bitmap.Save(stream, System.Drawing.Imaging.ImageFormat.Png);
                using var pix = Pix.LoadFromMemory(stream.ToArray());
                using var page = engine.Process(pix);
                recognized = page.GetText().Trim();
            });
            if (string.IsNullOrWhiteSpace(recognized))
            {
                ShowMessage("没有识别到文字，请框选更清晰的区域。");
                return;
            }
            var translated = await _translator.TranslateAsync(recognized);
            Clipboard.SetText(translated);
            ShowMessage("OCR 识别并翻译完成，译文已复制到剪贴板。");
        }
        catch (Exception ex) { ShowMessage("OCR 失败：" + ex.Message); }
    }

    private static void RestoreClipboard(IDataObject? data)
    {
        try
        {
            if (data is not null) Clipboard.SetDataObject(data, true);
            else Clipboard.Clear();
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
    public const uint VK_CONTROL = 0x11;
    public const uint VK_C = 0x43;
    public const uint VK_V = 0x56;
    private const uint KeyeventfKeyup = 0x0002;

    public event EventHandler? HotkeyPressed;
    public event EventHandler? OcrHotkeyPressed;

    public HotkeyWindow() => CreateHandle(new CreateParams());

    public bool Register(int id, uint modifiers, uint key) =>
        RegisterHotKey(Handle, id, modifiers | 0x4000 /* MOD_NOREPEAT */, key);

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WmHotkey) { if (m.WParam.ToInt32() == 2) OcrHotkeyPressed?.Invoke(this, EventArgs.Empty); else HotkeyPressed?.Invoke(this, EventArgs.Empty); }
        base.WndProc(ref m);
    }

    public static void SendChord(uint modifier, uint key)
    {
        keybd_event((byte)modifier, 0, 0, UIntPtr.Zero);
        keybd_event((byte)key, 0, 0, UIntPtr.Zero);
        keybd_event((byte)key, 0, KeyeventfKeyup, UIntPtr.Zero);
        keybd_event((byte)modifier, 0, KeyeventfKeyup, UIntPtr.Zero);
    }

    public static IntPtr GetForegroundWindowHandle() => GetForegroundWindow();
    public static uint GetClipboardSequenceNumber() => GetClipboardSequenceNumberNative();

    public void Dispose()
    {
        UnregisterHotKey(Handle, 1);
        UnregisterHotKey(Handle, 2);
        DestroyHandle();
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll", EntryPoint = "GetForegroundWindow")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", EntryPoint = "GetClipboardSequenceNumber")]
    private static extern uint GetClipboardSequenceNumberNative();
}

internal sealed class TranslationClient : IDisposable
{
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(8) };

    public async Task<string> TranslateAsync(string text)
    {
        // GitHub Insights labels are product concepts, not generic dictionary senses.
        var githubTerms = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["pulse"] = "活跃度概览",
            ["traffic"] = "流量",
            ["insights"] = "数据洞察",
            ["unique visitors"] = "独立访客",
            ["popular content"] = "热门内容",
            ["referring sites"] = "引荐来源",
            ["code frequency"] = "代码频率",
            ["dependency graph"] = "依赖关系图",
            ["contributors"] = "贡献者",
            ["clones"] = "克隆次数",
            ["views"] = "浏览量",
            ["stars"] = "星标",
            ["forks"] = "派生仓库",
            ["watchers"] = "关注者",
            ["commits"] = "提交记录",
            ["pull requests"] = "拉取请求",
            ["issues"] = "议题",
            ["discussions"] = "讨论"
        };
        if (githubTerms.TryGetValue(text.Trim(), out var term)) return term;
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

internal sealed class RegionCaptureForm : Form
{
    private Point start, end;
    private bool dragging;
    private Rectangle? selection;
    public RegionCaptureForm()
    {
        FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.Manual;
        Bounds = SystemInformation.VirtualScreen; TopMost = true; ShowInTaskbar = false;
        Cursor = Cursors.Cross; BackColor = Color.Black; Opacity = 0.28; DoubleBuffered = true; KeyPreview = true;
    }
    public Rectangle? CaptureRegion() { ShowDialog(); return selection; }
    protected override void OnMouseDown(MouseEventArgs e) { if (e.Button != MouseButtons.Left) return; start = PointToScreen(e.Location); end = start; dragging = true; }
    protected override void OnMouseMove(MouseEventArgs e) { if (dragging) { end = PointToScreen(e.Location); Invalidate(); } }
    protected override void OnMouseUp(MouseEventArgs e)
    {
        if (!dragging) return; end = PointToScreen(e.Location); dragging = false;
        selection = Rectangle.FromLTRB(Math.Min(start.X,end.X),Math.Min(start.Y,end.Y),Math.Max(start.X,end.X),Math.Max(start.Y,end.Y));
        Close();
    }
    protected override bool ProcessCmdKey(ref Message msg, Keys keyData) { if (keyData == Keys.Escape) { selection = null; Close(); return true; } return base.ProcessCmdKey(ref msg,keyData); }
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e); if (!dragging) return;
        var r = Rectangle.FromLTRB(Math.Min(start.X,end.X)-Left,Math.Min(start.Y,end.Y)-Top,Math.Max(start.X,end.X)-Left,Math.Max(start.Y,end.Y)-Top);
        using var pen = new Pen(Color.DeepSkyBlue,2); e.Graphics.DrawRectangle(pen,r);
    }
}

internal static class UpdateClient
{
    private const string ReleaseApi = "https://api.github.com/repos/Git-nowara/translate/releases/latest";

    public static async Task CheckAndInstallAsync(NotifyIcon tray)
    {
        try
        {
            var runningPath = Environment.ProcessPath ?? "";
            var standalone = string.Equals(Path.GetFileName(runningPath), "QuickTranslate.exe", StringComparison.OrdinalIgnoreCase);
            var target = standalone
                ? AppContext.BaseDirectory
                : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "QuickTranslate");
            var exe = standalone ? runningPath : Path.Combine(target, "QuickTranslate.exe");

            using var http = new HttpClient();
            http.DefaultRequestHeaders.UserAgent.ParseAdd("QuickTranslate-Windows");
            using var response = await http.GetAsync(ReleaseApi);
            if (response.StatusCode == System.Net.HttpStatusCode.NotFound)
            { tray.ShowBalloonTip(3000, "QuickTranslate", "暂时还没有正式发布的 Windows 更新版本。", ToolTipIcon.Info); return; }
            response.EnsureSuccessStatusCode();
            using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var root = json.RootElement;
            var tag = root.GetProperty("tag_name").GetString() ?? "";
            var current = Assembly.GetExecutingAssembly().GetName().Version ?? new Version(0, 0);
            if (!Version.TryParse(tag.TrimStart('v', 'V'), out var latest))
            { tray.ShowBalloonTip(2500, "QuickTranslate", "版本号格式无法识别。", ToolTipIcon.Warning); return; }
            if (standalone && latest <= current)
            { tray.ShowBalloonTip(2500, "QuickTranslate", "当前已经是最新版本。", ToolTipIcon.Info); return; }
            var asset = root.GetProperty("assets").EnumerateArray()
                .FirstOrDefault(x => x.GetProperty("name").GetString() == "QuickTranslate-Windows-x64.zip");
            if (asset.ValueKind == JsonValueKind.Undefined)
            { tray.ShowBalloonTip(3000, "QuickTranslate", "发现新版本，但 Windows 安装包尚未上传。", ToolTipIcon.Warning); return; }

            var script = Path.Combine(Path.GetTempPath(), "QuickTranslate-update.ps1");
            await File.WriteAllTextAsync(script, UpdaterScript);
            var psi = new ProcessStartInfo("powershell.exe") { UseShellExecute = false, CreateNoWindow = true };
            foreach (var arg in new[] { "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script,
                Environment.ProcessId.ToString(), asset.GetProperty("browser_download_url").GetString()!, target, exe })
                psi.ArgumentList.Add(arg);
            Process.Start(psi);
            Application.Exit();
        }
        catch (Exception ex)
        { tray.ShowBalloonTip(3500, "QuickTranslate", "检查更新失败：" + ex.Message, ToolTipIcon.Error); }
    }

    private const string UpdaterScript = """
param([int]$ProcessId,[string]$Url,[string]$Target,[string]$Exe)
$ErrorActionPreference='Stop'
$work=Join-Path $env:TEMP ('QT-'+[guid]::NewGuid().ToString('N'))
$backup=Join-Path $work 'backup'
try {
  New-Item -ItemType Directory -Force -Path $work | Out-Null
  Wait-Process -Id $ProcessId -ErrorAction SilentlyContinue
  $zip=Join-Path $work 'update.zip'
  Invoke-WebRequest -Uri $Url -OutFile $zip
  $dest=Join-Path $work 'files'
  Expand-Archive -Path $zip -DestinationPath $dest -Force
  if (Test-Path -LiteralPath $Target) {
    New-Item -ItemType Directory -Force -Path $backup | Out-Null
    Copy-Item -Path (Join-Path $Target '*') -Destination $backup -Recurse -Force
  }
  New-Item -ItemType Directory -Force -Path $Target | Out-Null
  Get-ChildItem -LiteralPath $dest -Force | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $Target -Recurse -Force
  }
  if (-not (Test-Path -LiteralPath $Exe)) { throw '更新包中没有 QuickTranslate.exe' }
  Start-Process -FilePath $Exe -WorkingDirectory $Target
  Remove-Item -LiteralPath $work -Recurse -Force
} catch {
  if (Test-Path -LiteralPath $Target) {
    Get-ChildItem -LiteralPath $Target -Force | Remove-Item -Recurse -Force
  }
  if (Test-Path -LiteralPath $backup) {
    Get-ChildItem -LiteralPath $backup -Force | ForEach-Object {
      Copy-Item -LiteralPath $_.FullName -Destination $Target -Recurse -Force
    }
  }
  if (Test-Path -LiteralPath $Exe) { Start-Process -FilePath $Exe -WorkingDirectory $Target }
  Add-Type -AssemblyName PresentationFramework
  [System.Windows.MessageBox]::Show("更新失败，已尝试恢复旧版本：$($_.Exception.Message)","QuickTranslate")
}
""";
}
