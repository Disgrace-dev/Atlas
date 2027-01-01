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
 static readonly Color Night=Color.FromArgb(15,24,35),Card=Color.FromArgb(30,46,66),Track=Color.FromArgb(23,36,51),Blue=Color.FromArgb(14,108,236),Soft=Color.FromArgb(178,195,216);
 readonly Label note=new Label(),address=new Label();
 readonly PictureBox qr=new PictureBox();
 readonly ListBox list=new ListBox();
 readonly Label empty=new Label();
 readonly Chip network=new Chip(),phones=new Chip(),programs=new Chip(),remove=new Chip(),add=new Chip(),renew=new Chip(),stop=new Chip();
 readonly System.Collections.Generic.List<IPAddress> networks=new System.Collections.Generic.List<IPAddress>();
 readonly System.Collections.Generic.Dictionary<IPAddress,string> adapters=new System.Collections.Generic.Dictionary<IPAddress,string>();
 IPAddress selected;
 bool showingApps;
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
  }
 }
 class Chip:Button{
  internal Color fill;
  bool over;
  public Chip(){FlatStyle=FlatStyle.Flat;FlatAppearance.BorderSize=0;Cursor=Cursors.Hand;DoubleBuffered=true;}
  protected override void OnMouseEnter(EventArgs e){over=true;base.OnMouseEnter(e);Invalidate();}
  protected override void OnMouseLeave(EventArgs e){over=false;base.OnMouseLeave(e);Invalidate();}
  protected override void OnPaint(PaintEventArgs e){
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
   using(var p=Round(ClientRectangle,Height/2))using(var b=new SolidBrush(over?ControlPaint.Light(fill,.12f):fill))e.Graphics.FillPath(b,p);
   TextRenderer.DrawText(e.Graphics,Text,Font,ClientRectangle,ForeColor,TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);
  }
 }
 static Font Face(float size,bool strong=false){return new Font(strong?"Segoe UI Semibold":"Segoe UI",size,GraphicsUnit.Pixel);}
 void Place(Control parent,Control c,int x,int y,int w,int h,string text,Color color,Color bg,int size,bool strong=false){
  c.Bounds=new Rectangle(x,y,w,h);c.Text=text;c.BackColor=bg;c.ForeColor=color;c.Font=Face(size,strong);
  var label=c as Label;if(label!=null){label.TextAlign=ContentAlignment.MiddleLeft;label.UseMnemonic=false;}
  parent.Controls.Add(c);
 }
 void ButtonAt(Control parent,Chip button,int x,int y,int w,int h,string text,Color bg,Action handler){
  Place(parent,button,x,y,w,h,text,Color.White,parent==this?Night:Card,15,true);
  button.fill=bg;
  button.Click+=(s,e)=>{try{handler();}catch(Exception ex){MessageBox.Show(this,ex.Message,"Атлас");}};
 }
 void Networks(){
  var popup=new ContextMenuStrip{ShowImageMargin=false,Font=Face(15),BackColor=Track,ForeColor=Color.White};
  foreach(var ip in networks){
   var item=popup.Items.Add((ip.Equals(selected)?"●  ":"    ")+adapters[ip]+"    "+ip);
   item.Click+=(s,e)=>SelectNetwork(ip);
  }
  popup.Items.Add("Обновить список").Click+=(s,e)=>FindNetworks();
  popup.Closed+=(s,e)=>BeginInvoke(new Action(popup.Dispose));
  popup.Show(network,new Point(0,network.Height+4));
 }
 void FindNetworks(){
  networks.Clear();adapters.Clear();
  foreach(var adapter in NetworkInterface.GetAllNetworkInterfaces().Where(n=>n.OperationalStatus==OperationalStatus.Up))
   foreach(var entry in adapter.GetIPProperties().UnicastAddresses)
    if(Local(entry.Address)&&!networks.Contains(entry.Address)){networks.Add(entry.Address);adapters[entry.Address]=adapter.Name;}
  if(networks.Count==0){
   if(listener!=null)listener.Stop();listener=null;selected=null;until=controlUntil=DateTime.MinValue;
   network.Text="Выбрать сеть  ▾";Status();return;
  }
  SelectNetwork(networks.Contains(selected)?selected:networks.First());
 }
 void SelectNetwork(IPAddress ip){
  selected=ip;
  network.Text=(adapters[ip].Length<=11?adapters[ip]:"Сеть")+"    "+selected+"    ▾";
  try{Listen();NewInvite();}
  catch(Exception){selected=null;until=DateTime.MinValue;Status();address.Text="Эта сеть или порт недоступны";}
 }
 static string Nonce(){
  var bytes=new byte[16];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(bytes);
  return BitConverter.ToString(bytes).Replace("-","").ToLowerInvariant();
 }
 string Invite(){return "atlas-link:1:"+selected+":"+pin+":"+challenge;}
 static Bitmap DrawCode(string text){
  using(var gen=new QRCodeGenerator())
  using(var data=gen.CreateQrCode(text,QRCodeGenerator.ECCLevel.M))
  using(var code=new QRCode(data)){
   return code.GetGraphic(Math.Max(1,270/data.ModuleMatrix.Count),Night,Color.White,true);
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
  qr.Visible=seconds>0;
  renew.Visible=seconds==0;
  renew.Text=selected==null?"Обновить сети":"Показать новый QR-код";
  address.Text=seconds>0?"Код действует ещё "+seconds+" с":selected==null?"Подключитесь к домашней сети":"Приём новых устройств закрыт";
  stop.Visible=DateTime.UtcNow<controlUntil;
  note.Text=stop.Visible?"Управление активно · "+devices[controller]:"Связь работает, пока это окно открыто";
 }
 void Persist(){
  Save("devices",json.Serialize(devices));
  if(controller!=null&&!devices.ContainsKey(controller))controlUntil=DateTime.MinValue;
  RefreshList();
 }
 void RefreshList(){
  phones.fill=showingApps?Track:Blue;programs.fill=showingApps?Blue:Track;
  phones.Invalidate();programs.Invalidate();
  list.Items.Clear();
  if(showingApps){foreach(var app in apps.Keys)list.Items.Add(app);}
  else{foreach(var d in devices)list.Items.Add(d.Value+"    ·    "+d.Key.Substring(0,8));}
  list.Visible=list.Items.Count>0;
  empty.Visible=list.Items.Count==0;
  empty.Text=showingApps?"Добавьте программу, чтобы запускать её с телефона.":"После сопряжения здесь появится ваш телефон.";
  add.Visible=showingApps;remove.Visible=list.Items.Count>0;
  remove.Text=showingApps?"Убрать":"Отключить телефон";
  if(list.Items.Count>0)list.SelectedIndex=0;
 }
 void RemoveSelected(){
  int i=list.SelectedIndex;if(i<0)return;
  var label=list.Items[i];
  if(!Yes("Удалить «"+label+"»?")||i>=list.Items.Count||!label.Equals(list.Items[i]))return;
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
 Atlas(string testFolder=null){
  if(testFolder!=null)folder=testFolder;
  Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
  Text="Атлас  ·  Связь с компьютером";BackColor=Night;ForeColor=Color.White;
  AutoScaleMode=AutoScaleMode.None;ClientSize=new Size(822,604);StartPosition=FormStartPosition.CenterScreen;
  FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;DoubleBuffered=true;
  var icon=new PictureBox{Bounds=new Rectangle(28,20,62,62),SizeMode=PictureBoxSizeMode.Zoom};
  using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Atlas.png"))
   using(var source=Image.FromStream(stream))icon.Image=new Bitmap(source);
  Controls.Add(icon);
  Place(this,new Label(),100,13,310,41,"Атлас",Color.White,Night,29,true);
  Place(this,new Label(),101,52,330,24,"Связь с компьютером",Soft,Night,16);
  ButtonAt(this,network,529,27,263,48,"Выбрать сеть  ▾",Card,Networks);
  var left=new Pane{Bounds=new Rectangle(28,101,356,419),tint=Card};
  var right=new Pane{Bounds=new Rectangle(400,101,394,419),tint=Card};
  Controls.Add(left);Controls.Add(right);
  Place(left,new Label(),24,16,312,34,"Подключить телефон",Color.White,Card,22,true);
  Place(left,new Label(),24,52,312,29,"Атлас  →  Меню  →  Устройства",Soft,Card,15);
  Place(left,qr,43,91,270,270,"",Night,Color.White,15);using(var p=Round(qr.ClientRectangle,21))qr.Region=new Region(p);qr.SizeMode=PictureBoxSizeMode.CenterImage;
  ButtonAt(left,renew,43,202,270,48,"Показать новый QR-код",Blue,NewInvite);
  Place(left,address,17,370,322,31,"Создаём защищённое соединение…",Soft,Card,15);address.TextAlign=ContentAlignment.MiddleCenter;
  ButtonAt(right,phones,20,20,171,45,"Телефоны",Blue,()=>{showingApps=false;RefreshList();});
  ButtonAt(right,programs,201,20,171,45,"Программы",Track,()=>{showingApps=true;RefreshList();});
  Place(right,empty,48,128,298,114,"",Soft,Card,18);empty.TextAlign=ContentAlignment.MiddleCenter;
  list.BorderStyle=BorderStyle.None;list.DrawMode=DrawMode.OwnerDrawFixed;list.ItemHeight=48;
  list.DrawItem+=(s,e)=>{
   if(e.Index<0)return;
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
   using(var path=Round(Rectangle.Inflate(e.Bounds,-1,-3),15))
   using(var brush=new SolidBrush((e.State&DrawItemState.Selected)!=0?Color.FromArgb(37,71,109):Track))e.Graphics.FillPath(brush,path);
   TextRenderer.DrawText(e.Graphics,list.Items[e.Index].ToString(),list.Font,Rectangle.Inflate(e.Bounds,-13,0),Color.White,TextFormatFlags.Left|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);
  };
  Place(right,list,21,86,352,252,"",Color.White,Card,16);
  ButtonAt(right,add,21,350,185,46,"Добавить программу",Blue,AddApp);
  ButtonAt(right,remove,213,350,160,46,"Отключить телефон",Track,RemoveSelected);
  remove.ForeColor=Color.FromArgb(255,168,162);
  Place(this,note,32,535,541,44,"",Soft,Night,16);
  ButtonAt(this,stop,567,536,227,44,"Остановить ввод",Blue,()=>{controlUntil=DateTime.MinValue;Status();});
  RefreshList();Status();
  var timer=new System.Windows.Forms.Timer{Interval=500};timer.Tick+=(s,e)=>Status();
  if(testFolder==null)Shown+=(s,e)=>{try{Init();timer.Start();}catch(Exception ex){MessageBox.Show(ex.Message);Close();}};
  FormClosing+=(s,e)=>{timer.Dispose();if(listener!=null)listener.Stop();};
 }
}
