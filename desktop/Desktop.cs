using System;
using System.IO;
using System.Reflection;
using System.Linq;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Net;
using System.Net.NetworkInformation;
using System.Windows.Forms;
using System.Security.Cryptography;
using QRCoder;

partial class Atlas {
 static readonly Color Night=Color.FromArgb(241,246,255),Card=Color.FromArgb(26,37,53),Track=Color.FromArgb(43,66,94),Paper=Color.FromArgb(13,20,30),Pale=Color.FromArgb(176,199,227),Blue=Color.FromArgb(118,186,255),Soft=Color.FromArgb(165,183,206);
 static readonly System.Drawing.Text.PrivateFontCollection fonts=new System.Drawing.Text.PrivateFontCollection();
 static readonly System.Collections.Generic.Dictionary<string,float[][]> symbols=LoadSymbols();
 static System.Collections.Generic.Dictionary<string,float[][]> LoadSymbols(){
  var assembly=typeof(Atlas).Assembly;
  using(var stream=assembly.GetManifestResourceStream("Inter.ttf"))
  using(var ms=new MemoryStream()){
   stream.CopyTo(ms);var data=ms.ToArray();
   var handle=System.Runtime.InteropServices.Marshal.AllocHGlobal(data.Length);
   System.Runtime.InteropServices.Marshal.Copy(data,0,handle,data.Length);
   fonts.AddMemoryFont(handle,data.Length);
  }
  using(var reader=new StreamReader(assembly.GetManifestResourceStream("icons.json")))
   return new System.Web.Script.Serialization.JavaScriptSerializer().Deserialize<System.Collections.Generic.Dictionary<string,float[][]>>(reader.ReadToEnd());
 }
 static void Symbol(Graphics g,string name,float x,float y,float size,Color tint){
  var state=g.Save();g.SmoothingMode=SmoothingMode.AntiAlias;
  g.TranslateTransform(x,y);g.ScaleTransform(size/24,size/24);
  using(var pen=new Pen(tint,1.9f){LineJoin=LineJoin.Round,StartCap=LineCap.Round,EndCap=LineCap.Round})
  foreach(var p in symbols[name]){
   if(p.Length==9&&Math.Abs(p[1]-p[7])<.05&&Math.Abs(p[2]-p[8])<.05){using(var dot=new SolidBrush(tint))g.FillEllipse(dot,p[1]-.95f,p[2]-.95f,1.9f,1.9f);continue;}
   using(var path=new GraphicsPath()){
    for(int i=3;i+5<p.Length;i+=6)path.AddBezier(p[i-2],p[i-1],p[i],p[i+1],p[i+2],p[i+3],p[i+4],p[i+5]);
    if(p[0]!=0)path.CloseFigure();
    g.DrawPath(pen,path);
   }
  }
  g.Restore(state);
 }
 static void Caption(Graphics g,string text,Font font,RectangleF area,Color color,bool centered){
  using(var brush=new SolidBrush(color))
  using(var layout=new StringFormat{Alignment=centered?StringAlignment.Center:StringAlignment.Near,LineAlignment=StringAlignment.Center,Trimming=StringTrimming.EllipsisCharacter,FormatFlags=StringFormatFlags.NoWrap}){
   g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
   g.DrawString(text,font,brush,area,layout);
  }
 }
 NotifyIcon tray;
 bool exiting;
 void RestoreWindow(){
  if(backgroundLaunch){Opacity=1;ShowInTaskbar=true;backgroundLaunch=false;}Show();WindowState=FormWindowState.Normal;Activate();
 }
 class MenuSkin:ToolStripProfessionalRenderer{
  public MenuSkin(){RoundedEdges=false;}
  protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e){e.Graphics.Clear(Card);}
  protected override void OnRenderImageMargin(ToolStripRenderEventArgs e){}
  protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e){}
  protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e){
   using(var p=new Pen(Track))e.Graphics.DrawLine(p,14,3,e.Item.Width-14,3);
  }
  protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e){
   if(!e.Item.Selected)return;
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
   using(var p=Round(new Rectangle(4,2,e.Item.Width-8,e.Item.Height-4),11))
   using(var brush=new SolidBrush(Track))e.Graphics.FillPath(brush,p);
  }
  protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e){
   Caption(e.Graphics,e.Text,e.Item.Font,new Rectangle(40,0,e.Item.Width-48,e.Item.Height),e.Item.ForeColor,false);
  }
  protected override void OnRenderItemImage(ToolStripItemImageRenderEventArgs e){

  }
 }
 static ContextMenuStrip Popup(){
  var menu=new ContextMenuStrip{Renderer=new MenuSkin(),DropShadowEnabled=true,Padding=new Padding(5),BackColor=Card,ShowImageMargin=false,ShowCheckMargin=false};
  menu.SizeChanged+=(s,e)=>{if(menu.Width>15&&menu.Height>15){using(var p=Round(menu.ClientRectangle,16))menu.Region=new Region(p);}};
  return menu;
 }
 static ToolStripMenuItem Option(ContextMenuStrip menu,string name,string text,Action action,bool danger=false){
  var item=new ToolStripMenuItem(text){Font=Face(14),Tag=name,ForeColor=danger?Rose:Night,AutoSize=false,Size=new Size(244,40),Image=new Bitmap(18,18)};
  item.Paint+=(s,e)=>Symbol(e.Graphics,name,13,11,18,item.ForeColor);
  item.Click+=(s,e)=>action();menu.Items.Add(item);
  return item;
 }
 void SetupTray(bool visible=true){
  var menu=Popup();
  Option(menu,"system","Открыть Атлас",RestoreWindow);
  var halt=Option(menu,"stop_circle","Остановить ввод",StopInput);
  var cancel=Option(menu,"timer","Отменить таймер",()=>{powerOwner=null;Status();});
  menu.Opening+=(s,e)=>{halt.Visible=controller!=null;cancel.Visible=powerOwner!=null;};
  menu.Items.Add(new ToolStripSeparator());
  Option(menu,"exit","Выйти",()=>{exiting=true;Close();},true);
  tray=new NotifyIcon{Icon=Icon,Text="AtlasLink",ContextMenuStrip=menu,Visible=visible};
  tray.DoubleClick+=(s,e)=>RestoreWindow();
 }
  readonly Label note=new Label(),address=new Label();
 readonly PictureBox qr=new PictureBox();
 readonly ListBox list=new ListBox(),allowed=new ListBox();
 readonly Label empty=new Label(),appEmpty=new Label();
 readonly Chip network=new Chip(),forget=new Chip(),remove=new Chip(),add=new Chip(),renew=new Chip(),stop=new Chip();
 readonly System.Collections.Generic.List<IPAddress> networks=new System.Collections.Generic.List<IPAddress>();
 readonly System.Collections.Generic.Dictionary<IPAddress,string> adapters=new System.Collections.Generic.Dictionary<IPAddress,string>();
 IPAddress selected;

 string challenge;
 int seconds;
 static void Library(){
  AppDomain.CurrentDomain.AssemblyResolve+=(s,e)=>{
   if(new AssemblyName(e.Name).Name!="QRCoder")return null;
   using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("QRCoder.dll")){
    using(var buffer=new MemoryStream()){stream.CopyTo(buffer);return Assembly.Load(buffer.ToArray());}
   }
  };
 }
 static GraphicsPath Round(Rectangle r,int radius){
  var path=new GraphicsPath();
  int d=Math.Min(Math.Min(r.Width,r.Height),radius*2);
  path.AddArc(r.Left,r.Top,d,d,180,90);path.AddArc(r.Right-d,r.Top,d,d,270,90);
  path.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);path.AddArc(r.Left,r.Bottom-d,d,d,90,90);
  path.CloseFigure();return path;
 }
 class Pane:Panel{
  internal Color tint;
  public Pane(){DoubleBuffered=true;}
  protected override void OnPaint(PaintEventArgs e){
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
   using(var p=Round(ClientRectangle,26))using(var b=new SolidBrush(tint))e.Graphics.FillPath(b,p);
   base.OnPaint(e);
  }
 }
 class Chip:Control{
  internal Color fill;internal string glyph;
  bool over,down;
  public Chip(){Cursor=Cursors.Hand;DoubleBuffered=true;SetStyle(ControlStyles.Selectable|ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.ResizeRedraw,true);TabStop=true;}
  protected override void OnMouseEnter(EventArgs e){over=true;base.OnMouseEnter(e);Invalidate();}
  protected override void OnMouseLeave(EventArgs e){over=down=false;base.OnMouseLeave(e);Invalidate();}
  protected override void OnMouseDown(MouseEventArgs e){down=true;base.OnMouseDown(e);Invalidate();}
  protected override void OnMouseUp(MouseEventArgs e){down=false;base.OnMouseUp(e);Invalidate();}
  protected override void OnKeyDown(KeyEventArgs e){if(e.KeyCode==Keys.Enter||e.KeyCode==Keys.Space){OnClick(EventArgs.Empty);e.Handled=true;}else base.OnKeyDown(e);}
  protected override void OnPaint(PaintEventArgs e){
   var g=e.Graphics;g.Clear(BackColor);g.SmoothingMode=SmoothingMode.AntiAlias;
   var r=Rectangle.Inflate(ClientRectangle,-1,-1);
   using(var p=Round(r,r.Height/2)){
    using(var brush=new SolidBrush(down?Track:over?ControlPaint.Light(fill,.13f):fill))g.FillPath(brush,p);
    if(Focused&&ShowFocusCues)using(var pen=new Pen(Blue))g.DrawPath(pen,p);
   }
   if(String.IsNullOrEmpty(Text)){Symbol(g,glyph,(Width-19)/2f,(Height-19)/2f,19,ForeColor);return;}
   float left=Math.Max(12,(Width-g.MeasureString(Text,Font).Width-26)/2);
   Symbol(g,glyph,left,(Height-18)/2,18,ForeColor);
   Caption(g,Text,Font,new RectangleF(left+26,0,Width-left-34,Height),ForeColor,false);
  }
 }
 static Font Face(float size,bool strong=false){return new Font(fonts.Families[0],size,strong?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel);}
 void Place(Control parent,Control c,int x,int y,int w,int h,string text,Color color,Color bg,int size,bool strong=false){
  c.Bounds=new Rectangle(x,y,w,h);c.Text=text;c.BackColor=bg;c.ForeColor=color;c.Font=Face(size,strong);
  var label=c as Label;if(label!=null){label.TextAlign=ContentAlignment.MiddleLeft;label.UseMnemonic=false;label.UseCompatibleTextRendering=true;}
  parent.Controls.Add(c);
 }
 void ButtonAt(Control parent,Chip button,int x,int y,int w,int h,string text,Color bg,Action handler){
  Place(parent,button,x,y,w,h,text,Color.White,parent==this?Paper:((Pane)parent).tint,15,true);
  button.fill=bg;if(button==forget||button==remove)button.Font=Face(14,true);
  button.ForeColor=bg==Blue?Paper:Night;
  button.glyph=button==network?"wifi":button==renew?"qr":button==add?"add":button==remove?"disconnect":button==forget?"trash":button==stop?"stop_circle":"timer";
  button.Click+=(s,e)=>{try{handler();}catch(Exception ex){MessageBox.Show(this,ex.Message,"Атлас");}};
 }
 void Networks(){
  var popup=Popup();
  foreach(var ip in networks)Option(popup,ip.Equals(selected)?"verified":"wifi",adapters[ip]+"   "+ip,()=>SelectNetwork(ip));
  Option(popup,"refresh","Обновить сети",FindNetworks);
  popup.Closed+=(s,e)=>BeginInvoke(new Action(popup.Dispose));
  popup.Show(network,new Point(0,network.Height+4));
 }
 void FindNetworks(){
  networks.Clear();adapters.Clear();
  foreach(var adapter in NetworkInterface.GetAllNetworkInterfaces().Where(n=>n.OperationalStatus==OperationalStatus.Up))
   foreach(var entry in adapter.GetIPProperties().UnicastAddresses)
    if(Local(entry.Address)&&!networks.Contains(entry.Address)){networks.Add(entry.Address);adapters[entry.Address]=adapter.Name;}
  if(networks.Count==0){
   if(listener!=null)listener.Stop();listener=null;selected=null;until=DateTime.MinValue;StopInput();
   network.Text="Выбрать сеть";Status();return;
  }
  SelectNetwork(networks.Contains(selected)?selected:networks.First());
 }
 void SelectNetwork(IPAddress ip){
  selected=ip;
  network.Text=(adapters[ip].Length<=11?adapters[ip]:"Сеть")+"    "+selected+"";
  try{Listen();Status();}
  catch(Exception){selected=null;until=DateTime.MinValue;Status();address.Text="Эта сеть или порт недоступны";}
 }
 static string Nonce(){
  var bytes=new byte[16];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(bytes);
  return BitConverter.ToString(bytes).Replace("-","").ToLowerInvariant();
 }
 string Invite(){return "https://disgrace-dev.github.io/Atlas/pair/#atlas-link:1:"+selected+":"+pin+":"+challenge;}
 static Bitmap DrawCode(string text){
  using(var gen=new QRCodeGenerator())
  using(var data=gen.CreateQrCode(text,QRCodeGenerator.ECCLevel.M))
  using(var code=new QRCode(data)){
   return code.GetGraphic(Math.Max(1,270/data.ModuleMatrix.Count),Paper,Color.White,true);
  }
 }
 void NewInvite(){
  if(selected==null){FindNetworks();return;}
  challenge=Nonce();
  using(var old=qr.Image){qr.Image=DrawCode(Invite());}
  until=DateTime.UtcNow.AddSeconds(90);Status();
 }
 bool ValidInvite(string value){
  return !String.IsNullOrEmpty(challenge)&&value==challenge&&DateTime.UtcNow<until;
 }
 void Status(){
  seconds=Math.Max(0,(int)Math.Ceiling((until-DateTime.UtcNow).TotalSeconds));
  if(seconds==0){challenge=null;if(qr.Image!=null){var old=qr.Image;qr.Image=null;old.Dispose();}}
  pairing.Visible=seconds>0;
  if(list.Parent!=null)list.Parent.Visible=seconds==0;
  address.Text="Одноразовый код  ·  "+seconds+" с";
  stop.Visible=controller!=null;
  cancelPower.Visible=powerOwner!=null;
  note.Text=powerOwner!=null?"Выключение в "+powerAt.ToLocalTime().ToString("HH:mm"):controller!=null?"Ввод  ·  "+devices[controller]:selected==null?"Сеть не выбрана":"В сети  ·  "+Environment.MachineName;
 }
 void Persist(){
  Save("devices",json.Serialize(devices));
  if(controller!=null&&!devices.ContainsKey(controller))StopInput();
  RefreshList();
 }
 void RefreshList(){
  foreach(var pair in new[]{list,allowed}){
   bool software=pair==allowed;
   int index=pair.SelectedIndex;
   pair.Items.Clear();
   if(software){foreach(var app in apps.Keys)pair.Items.Add(app);}
   else{foreach(var d in devices)pair.Items.Add(d.Value);}
   bool any=pair.Items.Count>0;
   pair.Visible=any;
   (software?appEmpty:empty).Visible=!any;
   (software?forget:remove).Visible=any;
   if(any)pair.SelectedIndex=Math.Max(0,Math.Min(index,pair.Items.Count-1));
  }
 }
 void Section(bool software,int x){
  var box=new Pane{Bounds=new Rectangle(x,92,396,368),tint=Card};
  Controls.Add(box);
  var rows=software?allowed:list;
  var hint=software?appEmpty:empty;
  var action=software?forget:remove;
  box.Paint+=(s,e)=>{
   Symbol(e.Graphics,software?"grid":"apps",21,26,22,Blue);
   if(rows.Items.Count==0){
    using(var b=new SolidBrush(Track))e.Graphics.FillEllipse(b,163,132,70,70);
    Symbol(e.Graphics,software?"window":"apps",181,150,34,Blue);
   }
  };
  Place(box,new Label(),52,15,168,44,software?"Программы":"Телефоны",Night,Card,20,true);
  Place(box,hint,18,216,360,38,software?"Нет программ":"Нет подключений",Soft,Card,15);
  hint.TextAlign=ContentAlignment.MiddleCenter;
  rows.BorderStyle=BorderStyle.None;rows.DrawMode=DrawMode.OwnerDrawFixed;rows.ItemHeight=53;
  rows.DrawItem+=(s,e)=>{
   if(e.Index<0||e.Index>=rows.Items.Count)return;
   var g=e.Graphics;
   using(var fill=new SolidBrush(Card))g.FillRectangle(fill,e.Bounds);
   g.SmoothingMode=SmoothingMode.AntiAlias;
   bool current=(e.State&DrawItemState.Selected)!=0;
   using(var path=Round(Rectangle.Inflate(e.Bounds,-1,-3),14))
   using(var brush=new SolidBrush(current?Track:Paper))g.FillPath(brush,path);
   Symbol(g,software?"window":"apps",16,e.Bounds.Y+17,19,current?Blue:Soft);
   Caption(g,rows.Items[e.Index].ToString(),rows.Font,new Rectangle(48,e.Bounds.Y,e.Bounds.Width-64,e.Bounds.Height),Night,false);
  };
  Place(box,rows,16,76,364,266,"",Night,Card,15);
  ButtonAt(box,action,software?282:279,17,40,40,"",Paper,()=>RemoveSelected(rows,software));
  action.AccessibleName=software?"Убрать из списка":"Отключить";action.ForeColor=Rose;
  if(software)ButtonAt(box,add,333,17,40,40,"",Track,AddApp);
  else ButtonAt(box,renew,330,17,40,40,"",Track,NewInvite);
  var trigger=software?add:renew;
  trigger.ForeColor=Blue;trigger.AccessibleName=software?"Добавить программу":"Показать QR-код";
  tips.SetToolTip(trigger,trigger.AccessibleName);tips.SetToolTip(action,action.AccessibleName);
 }
 void RemoveSelected(ListBox list,bool showingApps){
  int i=list.SelectedIndex;if(i<0)return;

  if(!showingApps){devices.Remove(devices.Keys.ElementAt(i));Persist();}
  else{apps.Remove(apps.Keys.ElementAt(i));Save("apps",json.Serialize(apps));RefreshList();}
 }
 void AddApp(){
  using(var picker=new OpenFileDialog{Filter="Программа Windows|*.exe"}){
   if(picker.ShowDialog(this)!=DialogResult.OK||!picker.FileName.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)||picker.FileName.StartsWith(@"\\"))return;
   apps[Path.GetFileNameWithoutExtension(picker.FileName)]=picker.FileName;
   Save("apps",json.Serialize(apps));RefreshList();
  }
 }
 readonly ToolTip tips=new ToolTip();
 readonly Pane pairing=new Pane();
 static readonly Color Rose=Color.FromArgb(255,154,157);
 [System.Runtime.InteropServices.DllImport("user32.dll")]static extern bool ReleaseCapture();
 [System.Runtime.InteropServices.DllImport("user32.dll")]static extern IntPtr SendMessage(IntPtr hwnd,int message,IntPtr wp,IntPtr lp);
 void DragWindow(object sender,MouseEventArgs e){
  if(e.Button!=MouseButtons.Left)return;
  ReleaseCapture();SendMessage(Handle,0xA1,(IntPtr)2,IntPtr.Zero);
 }
 void DismissInvite(){until=DateTime.MinValue;Status();}
 bool backgroundLaunch;
 readonly Chip startup=new Chip();
 const string RunPath=@"Software\Microsoft\Windows\CurrentVersion\Run";
 static string StartupCommand(string file){return "\""+file+"\" --tray";}
 static bool StartupEnabled(){
  using(var key=Microsoft.Win32.Registry.CurrentUser.OpenSubKey(RunPath))
   return key!=null&&String.Equals(key.GetValue("AtlasLink") as string,StartupCommand(Application.ExecutablePath),StringComparison.OrdinalIgnoreCase);
 }
 void ShowStartup(bool enabled){
  startup.glyph=enabled?"verified":"power";
  startup.fill=enabled?Track:Card;
  startup.ForeColor=enabled?Blue:Soft;
  startup.AccessibleName="Автозапуск "+(enabled?"включён":"выключен");
  tips.SetToolTip(startup,enabled?"Отключить запуск при входе в Windows":"Запускать в трее при входе в Windows");
  startup.Invalidate();
 }
 void ToggleStartup(){
  bool enabled=StartupEnabled();
  using(var key=Microsoft.Win32.Registry.CurrentUser.CreateSubKey(RunPath)){
   if(enabled)key.DeleteValue("AtlasLink",false);
   else key.SetValue("AtlasLink",StartupCommand(Application.ExecutablePath),Microsoft.Win32.RegistryValueKind.String);
  }
  ShowStartup(StartupEnabled());
 }
 Atlas(string testFolder=null,bool startInTray=false){
  if(startInTray){backgroundLaunch=true;Opacity=0;ShowInTaskbar=false;}
  if(testFolder!=null)folder=testFolder;
  Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
  Text="AtlasLink";BackColor=Paper;ForeColor=Night;
  AutoScaleMode=AutoScaleMode.None;ClientSize=new Size(856,540);StartPosition=FormStartPosition.CenterScreen;
  FormBorderStyle=FormBorderStyle.None;MaximizeBox=false;DoubleBuffered=true;
  using(var p=Round(ClientRectangle,24))Region=new Region(p);
  var icon=new PictureBox{Bounds=new Rectangle(25,21,48,48),SizeMode=PictureBoxSizeMode.Zoom};
  using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Atlas.png"))
   using(var source=Image.FromStream(stream))icon.Image=new Bitmap(source);
  Controls.Add(icon);
  var brand=new Label();
  Place(this,brand,81,18,171,54,"AtlasLink",Night,Paper,25,true);
  MouseDown+=DragWindow;brand.MouseDown+=DragWindow;icon.MouseDown+=DragWindow;
  ButtonAt(this,startup,255,23,162,44,"Автозапуск",Card,ToggleStartup);
  ShowStartup(testFolder==null&&StartupEnabled());
  ButtonAt(this,network,431,23,287,44,"Выбрать сеть",Card,Networks);
  var minimize=new Chip();var close=new Chip();
  ButtonAt(this,minimize,740,24,42,42,"",Card,()=>WindowState=FormWindowState.Minimized);
  ButtonAt(this,close,790,24,42,42,"",Card,Close);
  minimize.glyph="minus";close.glyph="close";minimize.AccessibleName="Свернуть";close.AccessibleName="В трей";
  Section(false,24);Section(true,436);
  Place(this,note,59,475,355,48,"",Soft,Paper,15);
  Paint+=(s,e)=>{Symbol(e.Graphics,controller!=null?"touchpad":"activity",28,489,20,Blue);
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;using(var frame=Round(new Rectangle(1,1,853,537),23))using(var pen=new Pen(Card))e.Graphics.DrawPath(pen,frame);};
  ButtonAt(this,cancelPower,431,478,198,42,"Отменить таймер",Track,()=>{powerOwner=null;Status();});
  ButtonAt(this,stop,639,478,192,42,"Остановить ввод",Track,StopInput);
  pairing.Bounds=new Rectangle(24,92,396,368);pairing.tint=Card;
  Controls.Add(pairing);pairing.BringToFront();
  Place(pairing,new Label(),20,6,296,45,"Подключение",Night,Card,19,true);
  var back=new Chip();ButtonAt(pairing,back,338,10,37,37,"",Paper,DismissInvite);
  back.glyph="close";back.AccessibleName="Закрыть код";
  Place(pairing,qr,63,52,270,270,"",Night,Color.White,15);
  using(var p=Round(qr.ClientRectangle,17))qr.Region=new Region(p);
  qr.SizeMode=PictureBoxSizeMode.CenterImage;
  Place(pairing,address,10,325,376,32,"",Pale,Card,14);
  address.TextAlign=ContentAlignment.MiddleCenter;
  KeyPreview=true;KeyDown+=(s,e)=>{if(e.KeyCode==Keys.Escape)DismissInvite();};
  Resize+=(s,e)=>{if(WindowState==FormWindowState.Minimized)DismissInvite();};
  RefreshList();Status();
  var timer=new System.Windows.Forms.Timer{Interval=500};var retryNetwork=DateTime.UtcNow.AddSeconds(12);timer.Tick+=(s,e)=>{PowerTick();Status();if(selected==null&&DateTime.UtcNow>=retryNetwork){retryNetwork=DateTime.UtcNow.AddSeconds(12);FindNetworks();}};
  if(testFolder==null)SetupTray();
  if(testFolder==null)Shown+=(s,e)=>{try{Init();timer.Start();if(startInTray)Hide();}catch(Exception ex){MessageBox.Show(ex.Message);exiting=true;Close();}};
  FormClosing+=(s,e)=>{
   if(!exiting&&tray!=null&&e.CloseReason==CloseReason.UserClosing){e.Cancel=true;DismissInvite();Hide();return;}
   if(tray!=null){tray.Visible=false;tray.ContextMenuStrip.Dispose();tray.Dispose();}
   timer.Dispose();tips.Dispose();if(listener!=null)listener.Stop();
  };
 }
}
