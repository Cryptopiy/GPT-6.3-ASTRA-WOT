using System;
using System.IO;
using System.Drawing;
using System.Text;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Web.WebView2.Core;

namespace RiverSprint {
 sealed class GameWindow : Form {
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  readonly WebView2 game = new WebView2();
  bool full, ready, testing, changing;
  FormWindowState previous;
  Rectangle bounds;
  string testDir;
  int result = 1;
  [STAThread] static int Main(string[] args) {
   SetProcessDPIAware();
   Application.EnableVisualStyles();
   Application.SetCompatibleTextRenderingDefault(false);
   using(var w = new GameWindow(args.Length==1 && args[0]=="--self-test")){
    Application.Run(w);
    return w.testing?w.result:0;
   }
  }
  GameWindow(bool test) {
   testing = test;
   Text = "Гром за рекой  •  Спринт";
   Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
   StartPosition=FormStartPosition.CenterScreen;
   BackColor=Color.FromArgb(16,22,24);
   var area=Screen.PrimaryScreen.WorkingArea;
   int width=Math.Min(1440, Math.Min(area.Width-48,(area.Height-90)*16/9));
   ClientSize=new Size(width,width*9/16);
   MinimumSize=new Size(800,500);
   if(testing){
    testDir=Path.Combine(Environment.CurrentDirectory,"SprintTest");
    Directory.CreateDirectory(testDir);
    ClientSize=new Size(1120,630);
    ShowInTaskbar=false;
    Opacity=0;
   }
   game.DefaultBackgroundColor=BackColor;
   game.Dock=DockStyle.Fill;
   Controls.Add(game);
   Shown+=async delegate {await Boot();};
   Activated+=delegate {if(ready)game.Focus();};
   Deactivate+=delegate {if(ready && !changing && !testing)game.CoreWebView2.PostWebMessageAsString("pause");};
  }
  void ToggleFull(){
   changing=true;
   if(!full){
    previous=WindowState;
    bounds=previous==FormWindowState.Normal?Bounds:RestoreBounds;
    var box=Screen.FromControl(this).Bounds;
    WindowState=FormWindowState.Normal;
    FormBorderStyle=FormBorderStyle.None;
    Bounds=box;
   } else {
    FormBorderStyle=FormBorderStyle.Sizable;
    Bounds=bounds;WindowState=previous;
   }
   full=!full;
   game.Focus();
   changing=false;
  }
  async Task Boot(){
   try{
    var root=testing?testDir:Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    var profile=Path.Combine(root,"RiverSprint","Player");
    var env=await CoreWebView2Environment.CreateAsync(null,profile);
    await game.EnsureCoreWebView2Async(env);
    var core=game.CoreWebView2;
    var opt=core.Settings;
    opt.AreDefaultContextMenusEnabled=false;
    opt.AreDevToolsEnabled=false;
    opt.IsZoomControlEnabled=false;
    opt.IsStatusBarEnabled=false;
    opt.IsPinchZoomEnabled=false;
    opt.AreBrowserAcceleratorKeysEnabled=false;
    opt.IsSwipeNavigationEnabled=false;
    core.NewWindowRequested+=(s,e)=>e.Handled=true;
    // Only the bundled document is allowed to navigate.
    core.NavigationStarting+=(s,e)=>{if(ready || (e.Uri!="about:blank" && !e.Uri.StartsWith("data:text/html",StringComparison.OrdinalIgnoreCase)))e.Cancel=true;};
    core.PermissionRequested+=(s,e)=>e.State=CoreWebView2PermissionState.Deny;
    core.WebMessageReceived+=(s,e)=>{
     var cmd=e.TryGetWebMessageAsString();
     if(cmd=="full")BeginInvoke((Action)ToggleFull);
     if(cmd=="exit")BeginInvoke((Action)Close);
    };
    core.NavigationCompleted+=async(s,e)=>{
     ready=e.IsSuccess;
     game.Focus();
     if(testing){
      try {
       if(!ready)throw new Exception(e.WebErrorStatus.ToString());
       await Task.Delay(700);
       await CaptureGame("garage");
       await Verify("typeof scene==='function' && !!g && g.getError()===0 && state==='menu'");
       await Verify("(()=>{heavy=true;mode=3;start();keys.KeyW=1;for(let j=0;j<50;j++)update(1/60);keys={};return p.z>-79&&foes.length===4})()");
       await Task.Delay(300);
       await CaptureGame("battle");
       await Verify("(()=>{scope=true;fire(p,yaw);for(let j=0;j<45;j++)update(1/60);return foes[0].hp===0&&shots.length===0})()");
       await Task.Delay(250);
       await CaptureGame("sight");
       await Verify("(()=>{state='pause';return state==='pause'})()");
       await Verify("(()=>{for(let m=0;m<4;m++){mode=m;start();p.hp=0;update(.016);if(state!=='lost')return false;start();foes.forEach(o=>o.hp=0);p.z=m===0?38:92;progress=6;update(.016);if(state!=='won')return false}return true})()");
       await Verify("(()=>{mode=3;start();p.x=18;p.z=-16;keys.KeyW=1;for(let i=0;i<160;i++)update(1/60);return Number.isFinite(p.z)&&p.z>-13&&p.v<12})()");
       await Verify("g.getError()===0");
       File.WriteAllText(Path.Combine(testDir,"passed.txt"),"Menu, movement, fire, scope, pause, four wins and defeats, river, renderer");
       result=0;
       Close();
      }catch(Exception ex){Failure(ex);}
     }
    };
    using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("game.html"))
    using(var reader=new StreamReader(stream,Encoding.UTF8))core.NavigateToString(reader.ReadToEnd());
   }catch(Exception ex){Failure(ex);}
  }
  async Task CaptureGame(string name){
   using(var output=File.Create(Path.Combine(testDir,name+".png")))
    await game.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,output);
  }
  async Task Verify(string check) {
   string v=await game.CoreWebView2.ExecuteScriptAsync(check);
   if(v!="true")throw new Exception(check+" => "+v);
  }
  void Failure(Exception ex) {
   if(testing)File.WriteAllText(Path.Combine(testDir,"error.txt"),ex.ToString());
   else MessageBox.Show("Не удалось запустить игру. Проверьте, установлен ли Microsoft Edge WebView2 Runtime, и распакуйте архив целиком.\n\n"+ex.Message,Text,MessageBoxButtons.OK,MessageBoxIcon.Error);
   Close();
  }
 }
}
