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
 static readonly Color Night=Color.FromArgb(15,24,35),Card=Color.FromArgb(30,46,66),Track=Color.FromArgb(226,238,255),Paper=Color.FromArgb(240,244,249),Pale=Color.FromArgb(188,209,240),Blue=Color.FromArgb(14,108,236),Soft=Color.FromArgb(84,100,123);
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
  Place(parent,button,x,y,w,h,text,Color.White,parent==this?Paper:((Pane)parent).tint,15,true);
  button.fill=bg;
  button.Click+=(s,e)=>{try{handler();}catch(Exception ex){MessageBox.Show(this,ex.Message,"Атлас");}};
 }
 void Networks(){
  var popup=new ContextMenuStrip{ShowImageMargin=false,Font=Face(15),BackColor=Color.White,ForeColor=Night};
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
  qr.Parent.Invalidate(new Rectangle(50,432,285,12));
  qr.Visible=seconds>0;
  renew.Visible=seconds==0;
  renew.Text=selected==null?"Обновить сети":"Показать новый QR-код";
  address.Text=seconds>0?"Код действует ещё "+seconds+" с":selected==null?"Подключитесь к домашней сети":"Приём новых устройств закрыт";
  stop.Visible=DateTime.UtcNow<controlUntil;
  cancelPower.Visible=powerOwner!=null;
  note.Text=powerOwner!=null?"Выключение в "+powerAt.ToLocalTime().ToString("HH:mm"):DateTime.UtcNow<controlUntil?"Управление активно · "+devices[controller]:selected==null?"Сеть не выбрана":"Связь работает, пока это окно открыто";
 }
 void Persist(){
  Save("devices",json.Serialize(devices));
  if(controller!=null&&!devices.ContainsKey(controller))controlUntil=DateTime.MinValue;
  RefreshList();
 }
 void RefreshList(){
  foreach(var pair in new[]{list,allowed}){
   bool software=pair==allowed;
   int index=pair.SelectedIndex;
   pair.Items.Clear();
   if(software){foreach(var app in apps.Keys)pair.Items.Add(app);}
   else{foreach(var d in devices)pair.Items.Add(d.Value+"    ·    "+d.Key.Substring(0,8));}
   bool any=pair.Items.Count>0;
   pair.Visible=any;
   (software?appEmpty:empty).Visible=!any;
   (software?forget:remove).Visible=any;
   if(any)pair.SelectedIndex=Math.Max(0,Math.Min(index,pair.Items.Count-1));
  }
 }
 void Section(bool software,int top){
  var box=new Pane{Bounds=new Rectangle(432,top,466,224),tint=Color.White};
  Controls.Add(box);
  var rows=software?allowed:list;
  var hint=software?appEmpty:empty;
  var action=software?forget:remove;
  box.Paint+=(s,e)=>{
   var g=e.Graphics;
   using(var b=new SolidBrush(Track))g.FillEllipse(b,22,18,40,40);
   using(var pen=new Pen(Blue,2)){
    if(software){
     for(int i=0;i<4;i++)using(var p=Round(new Rectangle(33+i%2*11,29+i/2*11,7,7),2))g.DrawPath(pen,p);
    }else{
     using(var p=Round(new Rectangle(35,27,14,22),3))g.DrawPath(pen,p);
     g.DrawLine(pen,40,45,44,45);
    }
   }
  };
  Place(box,new Label(),71,17,202,41,software?"Программы":"Телефоны",Night,Color.White,21,true);
  Place(box,hint,27,72,406,122,software?"Добавьте программу, чтобы запускать её по имени из чата Атласа.":"Отсканируйте код слева. Здесь появятся телефоны с доступом к этому компьютеру.",Soft,Color.White,17);
  rows.BorderStyle=BorderStyle.None;rows.DrawMode=DrawMode.OwnerDrawFixed;rows.ItemHeight=46;
  rows.DrawItem+=(s,e)=>{
   if(e.Index<0||e.Index>=rows.Items.Count)return;
   e.Graphics.FillRectangle(Brushes.White,e.Bounds);
   e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
   using(var path=Round(Rectangle.Inflate(e.Bounds,-1,-2),13))
   using(var brush=new SolidBrush((e.State&DrawItemState.Selected)!=0?Track:Paper))e.Graphics.FillPath(brush,path);
   TextRenderer.DrawText(e.Graphics,rows.Items[e.Index].ToString(),rows.Font,Rectangle.Inflate(e.Bounds,-15,0),Night,TextFormatFlags.Left|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);
  };
  Place(box,rows,22,66,422,140,"",Night,Color.White,16,true);
  ButtonAt(box,action,software?216:311,20,software?97:133,36,software?"Убрать":"Отключить",Paper,()=>RemoveSelected(rows,software));
  action.ForeColor=Color.FromArgb(179,55,61);
  if(software)ButtonAt(box,add,320,20,124,36,"+  Добавить",Blue,AddApp);
 }
 void RemoveSelected(ListBox list,bool showingApps){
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
  Text="Атлас  ·  Связь с компьютером";BackColor=Paper;ForeColor=Night;
  AutoScaleMode=AutoScaleMode.None;ClientSize=new Size(928,630);StartPosition=FormStartPosition.CenterScreen;
  FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;DoubleBuffered=true;
  var icon=new PictureBox{Bounds=new Rectangle(28,20,62,62),SizeMode=PictureBoxSizeMode.Zoom};
  using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Atlas.png"))
   using(var source=Image.FromStream(stream))icon.Image=new Bitmap(source);
  Controls.Add(icon);
  Place(this,new Label(),103,16,310,39,"Атлас",Night,Paper,29,true);
  Place(this,new Label(),104,53,330,24,"Управление компьютером",Soft,Paper,16);
  ButtonAt(this,network,599,23,299,48,"Выбрать сеть  ▾",Color.White,Networks);
  network.ForeColor=Night;
  var left=new Pane{Bounds=new Rectangle(30,99,382,466),tint=Card};
  Controls.Add(left);
  Place(left,new Label(),30,22,324,38,"Подключить телефон",Color.White,Card,24,true);
  Place(left,new Label(),31,59,324,30,"Атлас   →   Меню   →   Устройства",Pale,Card,16);
  Place(left,qr,56,110,270,270,"",Night,Color.White,15);
  using(var p=Round(qr.ClientRectangle,21))qr.Region=new Region(p);
  qr.SizeMode=PictureBoxSizeMode.CenterImage;
  ButtonAt(left,renew,56,216,270,48,"Показать новый QR-код",Blue,NewInvite);
  Place(left,address,17,396,348,30,"Подключение…",Pale,Card,16);
  address.TextAlign=ContentAlignment.MiddleCenter;
  left.Paint+=(s,e)=>{
   using(var pen=new Pen(Color.FromArgb(65,84,119),4)){
    e.Graphics.DrawLine(pen,56,437,326,437);
    pen.Color=Color.FromArgb(108,178,255);
    if(seconds>0)e.Graphics.DrawLine(pen,56,437,56+3*seconds,437);
   }
  };
  Section(false,99);Section(true,341);
  Place(this,note,32,572,411,49,"",Soft,Paper,16);
  note.AutoEllipsis=true;
  ButtonAt(this,cancelPower,448,574,206,43,"Отменить таймер",Blue,()=>{powerOwner=null;Status();});
  ButtonAt(this,stop,669,574,229,43,"Остановить ввод",Blue,()=>{controlUntil=DateTime.MinValue;Status();});
  RefreshList();Status();
  var timer=new System.Windows.Forms.Timer{Interval=500};timer.Tick+=(s,e)=>{PowerTick();Status();};
  if(testFolder==null)Shown+=(s,e)=>{try{Init();timer.Start();}catch(Exception ex){MessageBox.Show(ex.Message);Close();}};
  FormClosing+=(s,e)=>{timer.Dispose();if(listener!=null)listener.Stop();};
 }
}
