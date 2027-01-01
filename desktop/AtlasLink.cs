using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Atlas : Form {
 const int Max=18000000, FileMax=12000000;
 readonly string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"AtlasLink");
 readonly Dictionary<string,string> devices=new Dictionary<string,string>();
 readonly Dictionary<string,string> apps=new Dictionary<string,string>();
 readonly ListBox list=new ListBox { Dock=DockStyle.Fill };
 readonly Label note=new Label { Dock=DockStyle.Bottom,Height=54 };
 readonly Button allow=new Button { Text="Подключить устройство",Width=209,Height=40 };
 readonly Label address=new Label { Dock=DockStyle.Top,Height=84 };
 readonly ComboBox interfaces=new ComboBox {Dock=DockStyle.Top,DropDownStyle=ComboBoxStyle.DropDownList};
 readonly SemaphoreSlim slots=new SemaphoreSlim(6);
 TcpListener listener;
 X509Certificate2 cert;
 string pin;
 DateTime until,controlUntil;
 string controller;
 readonly JavaScriptSerializer json=new JavaScriptSerializer{MaxJsonLength=Max,RecursionLimit=12};
 static string Hash(byte[] value){using(var h=SHA256.Create())return BitConverter.ToString(h.ComputeHash(value)).Replace("-","").ToLowerInvariant();}
 static bool Local(IPAddress ip){var b=ip.GetAddressBytes();return b.Length==4&&(b[0]==10||b[0]==192&&b[1]==168||b[0]==172&&b[1]>=16&&b[1]<=31);}
 static string Field(Map data,string key){return data.ContainsKey(key)?data[key] as string??"":"";}
 void Save(string key,string text){
  var file=Path.Combine(folder,key);
  var temp=file+".tmp";
  File.WriteAllBytes(temp,ProtectedData.Protect(Encoding.UTF8.GetBytes(text),null,DataProtectionScope.CurrentUser));
  if(File.Exists(file)) File.Replace(temp,file,null);else File.Move(temp,file);
 }
 string LoadText(string key){
  var path=Path.Combine(folder,key);
  return File.Exists(path)?Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(path),null,DataProtectionScope.CurrentUser)):null;
 }
 X509Certificate2 Certificate(){
  using(var store=new X509Store(StoreName.My,StoreLocation.CurrentUser)){
   store.Open(OpenFlags.ReadOnly);
   foreach(var c in store.Certificates)
    if(c.Subject=="CN=Atlas Local Link"&&c.HasPrivateKey&&c.NotAfter>DateTime.Now.AddDays(1)&& c.Issuer==c.Subject)return c;
  }
  return null;
 }
 void Init(){
  Directory.CreateDirectory(folder);
  foreach(var pair in json.Deserialize<Dictionary<string,string>>(LoadText("devices")??"{}"))devices.Add(pair.Key,pair.Value);
  foreach(var pair in json.Deserialize<Dictionary<string,string>>(LoadText("apps")??"{}"))apps.Add(pair.Key,pair.Value);
  RefreshList();
  cert=Certificate();
  if(cert==null){
   using(var p=Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe"),"-NoProfile -NonInteractive -Command \"New-SelfSignedCertificate -Subject 'CN=Atlas Local Link' -CertStoreLocation Cert:\\CurrentUser\\My -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddYears(3) -Type SSLServerAuthentication | Out-Null\""){UseShellExecute=false,CreateNoWindow=true}))p.WaitForExit(30000);
   cert=Certificate();
  }
  if(cert==null)throw new Exception("Windows не создала сертификат для локальной сети.");
  pin=Hash(cert.RawData).Substring(0,24);
  foreach(var ip in Dns.GetHostAddresses(Dns.GetHostName()).Where(Local)) interfaces.Items.Add(ip);
  if(interfaces.Items.Count==0) throw new Exception("Подключитесь к домашней сети и запустите Атлас снова.");
  interfaces.SelectedIndex=0;
 }
 void Listen(){
  if(listener!=null)listener.Stop();
  until=controlUntil=DateTime.MinValue;
  var server=listener=new TcpListener((IPAddress)interfaces.SelectedItem,48761);
  server.Start(8);
  ThreadPool.QueueUserWorkItem(delegate{
   while(true){
    TcpClient socket;
    try{socket=server.AcceptTcpClient();}catch{return;}
    if(!Local(((IPEndPoint)socket.Client.RemoteEndPoint).Address)||!slots.Wait(0)){socket.Close();continue;}
    ThreadPool.QueueUserWorkItem(delegate{
     try{if(server==listener) Serve(socket,server);}catch{}finally{socket.Close();slots.Release();}
    });
   }
  });
  Status();
 }
 void Serve(TcpClient socket,TcpListener source){
  socket.ReceiveTimeout=12000;socket.SendTimeout=15000;socket.NoDelay=true;
  using(var tls=new SslStream(socket.GetStream())){
   tls.AuthenticateAsServer(cert,false,SslProtocols.Tls12,false);
   var parser=new JavaScriptSerializer{MaxJsonLength=Max,RecursionLimit=10};
   var buf=new byte[8192];
   using(var input=new MemoryStream()){
    while(true){
     int n=tls.Read(buf,0,buf.Length);
     if(n==0||input.Length+n>Max)return;
     int end=Array.IndexOf(buf,(byte)10,0,n);
     input.Write(buf,0,end<0?n:end);
     if(end<0)continue;
     var req=parser.Deserialize<Map>(Encoding.UTF8.GetString(input.GetBuffer(),0,(int)input.Length));
     object answer;
     try{answer=Invoke(new Func<object>(()=>source==listener?Dispatch(req):new {error="Сеть изменилась"}));}
     catch{answer=new {error="Windows не выполнила действие"};}
     var bytes=Encoding.UTF8.GetBytes(parser.Serialize(answer)+"\n");
     tls.Write(bytes,0,bytes.Length);tls.Flush();
     if(Field(req,"op")!="pointer")return;
     socket.ReceiveTimeout=300000;input.SetLength(0);
    }
   }
  }
 }
 bool confirming;
 bool Yes(string message){if(confirming)return false;confirming=true;try{return MessageBox.Show(this,message,"Атлас",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)==DialogResult.Yes;}finally{confirming=false;}}
 static string CleanName(string name){
  var value=Regex.Replace(name,@"[^\p{L}\d _.-]","").Trim().Trim('.');
  return value.Substring(0,Math.Min(100,value.Length));
 }
 object Dispatch(Map req){
  string token=Field(req,"token"),op=Field(req,"op");
  if(!Regex.IsMatch(token,@"\A[a-f0-9]{64}\z"))return new {error="Неверный ключ"};
  string id=Hash(Encoding.ASCII.GetBytes(token));
  var denied=new {error="Доступ запрещён или сеанс закончился"};
  if(op=="pair"){
   string label=CleanName(Field(req,"name"));
   if(DateTime.UtcNow>=until||label==""||devices.Count>=16)return denied;
   until=DateTime.MinValue; Status();
   if(!Yes("Подключить «"+label+"»?\nСверьте код на телефоне   "+id.Substring(0,8)+"\nУстройство сможет получать опубликованные данные и отключать другие устройства."))return denied;
   devices[id]=label;Persist();
   return new {ok=true};
  }
  if(!devices.ContainsKey(id))return denied;
  var who=devices[id];
  switch(op){
   case "info":return new {devices=devices.Select(e=>new {id=e.Key.Substring(0,16),name=e.Value,self=e.Key==id}).ToArray(),apps=apps.Keys.ToArray(),updated=LoadText("time"),pc=Environment.MachineName};
   case "remove":{
    var key=devices.Keys.FirstOrDefault(x=>x.Substring(0,16)==Field(req,"id"));
    if(key==null)return denied;
    devices.Remove(key);Persist();break;
   }
   case "push":{
    var value=Field(req,"data");
    if(value.Length==0||Encoding.UTF8.GetByteCount(value)>8000000)return denied;
    Save("sync",value); Save("time",who+" · "+DateTime.Now.ToString("dd.MM.yyyy HH:mm"));break;
   }
   case "pull":return new {data=LoadText("sync")};
   case "clear":ClearData();break;
   case "send":{
    var data=Convert.FromBase64String(Field(req,"data"));
    if(data.Length>FileMax)return denied;
    using(var save=new SaveFileDialog{FileName=CleanName(Field(req,"name")),Title=who+" · Сохранить файл",OverwritePrompt=true}){
     if(save.ShowDialog(this)!=DialogResult.OK||!devices.ContainsKey(id))return denied;
     File.WriteAllBytes(save.FileName,data);
    }break;
   }
   case "receive":{
    using(var file=new OpenFileDialog{Title=who+" · Выберите файл для отправки",CheckFileExists=true}){
     if(file.ShowDialog(this)!=DialogResult.OK||!devices.ContainsKey(id))return denied;
     if(new FileInfo(file.FileName).Length>FileMax)return new {error="Максимальный размер файла — 12 МБ"};
     return new {name=Path.GetFileName(file.FileName),data=Convert.ToBase64String(File.ReadAllBytes(file.FileName))};
    }
   }
   case "start":{
    string path;
    if(!apps.TryGetValue(Field(req,"app"),out path)||!File.Exists(path))return denied;
    Process.Start(new ProcessStartInfo(path){UseShellExecute=false});break;
   }
   case "lock":if(!LockWorkStation())return denied;break;
   case "off":case "restart":
    if(!Yes(who+(op=="off"?" · Выключить компьютер?":" · Перезагрузить компьютер?"))||!devices.ContainsKey(id))return denied;
    Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"shutdown.exe"),(op=="off"?"/s":"/r")+" /t 0"){UseShellExecute=false,CreateNoWindow=true});break;
   case "control":
    if(!Yes(who+" · Разрешить мышь и ввод текста на 5 минут?")||!devices.ContainsKey(id))return denied;
    controller=id;controlUntil=DateTime.UtcNow.AddMinutes(5);Status();break;
   case "stop":if(id==controller){controlUntil=DateTime.MinValue;Status();}break;
   case "pointer":
    if(id!=controller||DateTime.UtcNow>=controlUntil)return denied;
    MouseAction(req);break;
   default:return denied;
  }
  return new {ok=true};
 }

 [DllImport("user32.dll")]static extern bool LockWorkStation();
 [DllImport("user32.dll")]static extern void mouse_event(uint flags,int x,int y,int data,UIntPtr info);
 [DllImport("user32.dll")]static extern void keybd_event(byte key,byte scan,uint flags,UIntPtr info);
 [StructLayout(LayoutKind.Sequential)]struct Input{public int type;public int alignment;public uint unionStart;public int flags,time;public IntPtr extra,padding;}
 [DllImport("user32.dll")]static extern uint SendInput(uint count,Input[] inputs,int size);
 static int Delta(Map req,string key){return Math.Max(-600,Math.Min(600,Convert.ToInt32(req[key])));}
 static void MouseAction(Map req){
  switch(Field(req,"kind")){
   case "move":mouse_event(1,Delta(req,"x"),Delta(req,"y"),0,UIntPtr.Zero);break;
   case "left":case "right":
    uint flag=Field(req,"kind")=="left"?2u:8u;
    mouse_event(flag,0,0,0,UIntPtr.Zero);mouse_event(flag*2,0,0,0,UIntPtr.Zero);break;
   case "scroll":mouse_event(2048,0,0,Delta(req,"y"),UIntPtr.Zero);break;
   case "enter":case "back":
    byte key=Field(req,"kind")=="enter"?(byte)13:(byte)8;
    keybd_event(key,0,0,UIntPtr.Zero);keybd_event(key,0,2,UIntPtr.Zero);break;
   case "text":
    foreach(char c in Field(req,"text").Where(c=>!char.IsControl(c)).Take(500)){
     var input=new Input{type=1,unionStart=(uint)c<<16,flags=4};
     var up=input;up.flags=6;
     if(SendInput(2,new[]{input,up},Marshal.SizeOf(input))!=2)throw new IOException();
    }break;
  }
 }
 void Status(){
  address.Text=DateTime.UtcNow<until?"Отпечаток для подключения · 90 секунд\n"+String.Join("  ",Enumerable.Range(0,6).Select(i=>pin.Substring(i*4,4))):"Связь по домашней сети · порт 48761\nПриём новых устройств закрыт";
  note.Text=(DateTime.UtcNow<controlUntil?"Управление активно · нажмите «Остановить ввод»":"Мышь и клавиатура отключены")+"\nЗакройте окно, чтобы остановить сервер.";
 }
 void ClearData(){foreach(string name in new[]{"sync","time"})File.Delete(Path.Combine(folder,name));}
 void Persist(){Save("devices",json.Serialize(devices));if(devices.Count==0)ClearData();if(controller!=null&&!devices.ContainsKey(controller))controlUntil=DateTime.MinValue;RefreshList();}
 void RefreshList(){list.Items.Clear();foreach(var pair in devices)list.Items.Add(pair.Value+"  ·  "+pair.Key.Substring(0,8));foreach(var a in apps.Keys)list.Items.Add("Программа  ·  "+a);}
 void ActionButton(FlowLayoutPanel row,string title,Action handler){
  var button=new Button{Text=title,AutoSize=true,Height=40,Padding=new Padding(6)};
  button.Click+=(s,e)=>{try{handler();}catch(Exception ex){MessageBox.Show(ex.Message);}};row.Controls.Add(button);
 }
 Atlas(string testFolder=null){
  if(testFolder!=null)folder=testFolder;
  Text="Атлас  ·  Устройства";Font=new Font("Segoe UI",11);Size=new Size(710,540);MinimumSize=Size;Padding=new Padding(20);StartPosition=FormStartPosition.CenterScreen;
  BackColor=Color.FromArgb(242,246,251);
  list.BorderStyle=BorderStyle.None;
  list.Font=new Font("Segoe UI",13);list.ForeColor=Color.FromArgb(24,43,69);
  address.Padding=new Padding(0,12,0,0);
  address.Font=new Font("Segoe UI Semibold",13);address.ForeColor=Color.FromArgb(23,66,125);
  allow.BackColor=Color.FromArgb(21,101,208);allow.ForeColor=Color.White;allow.FlatStyle=FlatStyle.Flat;
  var buttons=new FlowLayoutPanel{Dock=DockStyle.Bottom,Height=114};
  Controls.Add(list);Controls.Add(note);Controls.Add(buttons);Controls.Add(address);Controls.Add(interfaces);
  allow.Click+=(s,e)=>{until=DateTime.UtcNow.AddSeconds(90);Status();};buttons.Controls.Add(allow);
  ActionButton(buttons,"Добавить программу",()=>{
   using(var picker=new OpenFileDialog{Filter="Программа Windows|*.exe"}){
    if(picker.ShowDialog(this)!=DialogResult.OK||!picker.FileName.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)||picker.FileName.StartsWith(@"\\"))return;
    apps[Path.GetFileNameWithoutExtension(picker.FileName)]=picker.FileName;
    Save("apps",json.Serialize(apps));RefreshList();
   }
  });
  ActionButton(buttons,"Удалить выбранное",()=>{
   int i=list.SelectedIndex;if(i<0)return;var label=list.Items[i];if(!Yes("Удалить выбранное подключение или программу?")||i>=list.Items.Count||!label.Equals(list.Items[i]))return;
   if(i<devices.Count){devices.Remove(devices.Keys.ElementAt(i));Persist();}
   else{apps.Remove(apps.Keys.ElementAt(i-devices.Count));Save("apps",json.Serialize(apps));RefreshList();}
  });
  ActionButton(buttons,"Остановить ввод",()=>{controlUntil=DateTime.MinValue;Status();});
  ActionButton(buttons,"Стереть копию",()=>{if(Yes("Удалить данные синхронизации с ПК?"))ClearData();});
  interfaces.SelectedIndexChanged+=(s,e)=>Listen();
  var timer=new System.Windows.Forms.Timer{Interval=1000};timer.Tick+=(s,e)=>Status();timer.Start();
  Shown+=(s,e)=>{try{Init();}catch(Exception ex){MessageBox.Show(ex.Message);Close();}};
  FormClosing+=(s,e)=>{if(listener!=null)listener.Stop();};
 }
 [STAThread]static void Main(string[] args){
  if(args.Length==1&&args[0]=="--test"){
   if(!Local(IPAddress.Parse("192.168.10.1"))||Local(IPAddress.Parse("8.8.8.8"))||Marshal.SizeOf(typeof(Input))!=40||CleanName("a/b:c")!="abc") Environment.Exit(1);
   return;
  }
  Application.EnableVisualStyles();Application.Run(new Atlas());
 }
}
