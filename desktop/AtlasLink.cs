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
 readonly SemaphoreSlim slots=new SemaphoreSlim(6);
 TcpListener listener;
 X509Certificate2 cert;
 string pin;
 DateTime until;
 object activeChannel;
 void StopInput(){controller=null;activeChannel=null;Status();}
 void EndChannel(object channel){if(activeChannel==channel)StopInput();}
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
  // Older installations granted narrower permissions.
  if(devices.Count>0 && LoadText("permission59")==null){
   foreach(var item in devices.ToArray()){
    if(!Yes("Оставить доступ для «"+item.Value+"» ("+item.Key.Substring(0,8)+")?\nПосле обновления телефон сможет управлять вводом, снимать экран и выключать ПК без повторных запросов, в том числе в трее. «Нет» отключит телефон."))devices.Remove(item.Key);
   }
   Persist();
  }
  Save("permission59","1");
  RefreshList();
  cert=Certificate();
  if(cert==null){
   using(var p=Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe"),"-NoProfile -NonInteractive -Command \"New-SelfSignedCertificate -Subject 'CN=Atlas Local Link' -CertStoreLocation Cert:\\CurrentUser\\My -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddYears(3) -Type SSLServerAuthentication | Out-Null\""){UseShellExecute=false,CreateNoWindow=true}))p.WaitForExit(30000);
   cert=Certificate();
  }
  if(cert==null)throw new Exception("Windows не создала сертификат для локальной сети.");
  pin=Hash(cert.RawData);
  FindNetworks();
 }
 void Listen(){
  if(listener!=null)listener.Stop();
  until=DateTime.MinValue;StopInput();
  var server=listener=new TcpListener(selected,48761);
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
  var channel=new object();
  bool stream=false;
  try{using(var tls=new SslStream(socket.GetStream())){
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
     string op=Field(req,"op");
     if(stream&&op!="pointer")return;
     try{answer=Invoke(new Func<object>(()=>{
      if(source!=listener)return new {error="Сеть изменилась"};
      var result=Dispatch(req,channel);
      stream=activeChannel==channel;
      return result;
     }));}
     catch{answer=new {error="Windows не выполнила действие"};}
     var bytes=Encoding.UTF8.GetBytes(parser.Serialize(answer)+"\n");
     tls.Write(bytes,0,bytes.Length);tls.Flush();
     if(!stream)return;
     socket.ReceiveTimeout=26000;input.SetLength(0);
    }
   }
  }
  }finally{if(stream&&!IsDisposed)BeginInvoke(new Action(()=>EndChannel(channel)));}
 }
 bool confirming;
 bool Yes(string message){if(confirming)return false;confirming=true;try{return MessageBox.Show(this,message,"Атлас",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)==DialogResult.Yes;}finally{confirming=false;}}
 static string CleanName(string name){
  var value=Regex.Replace(name,@"[^\p{L}\d _.-]","").Trim().Trim('.');
  return value.Substring(0,Math.Min(100,value.Length));
 }
 object Dispatch(Map req,object channel=null){
  string token=Field(req,"token"),op=Field(req,"op");
  if(!Regex.IsMatch(token,@"\A[a-f0-9]{64}\z"))return new {error="Неверный ключ"};
  string id=Hash(Encoding.ASCII.GetBytes(token));
  var denied=new {error="Доступ запрещён или сеанс закончился"};
  if(op=="pair"){
   string label=CleanName(Field(req,"name"));
   if(!ValidInvite(Field(req,"challenge"))||label==""||(devices.Count>=16&&!devices.ContainsKey(id)))return denied;
   until=DateTime.MinValue; Status();
   devices[id]=label;Persist();
   return new {ok=true};
  }
  if(!devices.ContainsKey(id))return denied;
  var who=devices[id];
  switch(op){
   case "info":
    var model=CleanName(Field(req,"name"));
    if(model!=""&&model!=who){devices[id]=model;Persist();}
    return new {apps=apps.Keys.ToArray(),pc=Environment.MachineName};
   case "remove":devices.Remove(id);Persist();break;
   case "send":{
    if(!Visible)RestoreWindow();
    var data=Convert.FromBase64String(Field(req,"data"));
    if(data.Length>FileMax)return denied;
    using(var save=new SaveFileDialog{FileName=CleanName(Field(req,"name")),Title=who+" · Сохранить файл",OverwritePrompt=true}){
     if(save.ShowDialog(this)!=DialogResult.OK||!devices.ContainsKey(id))return denied;
     File.WriteAllBytes(save.FileName,data);
    }break;
   }
   case "receive":{
    if(!Visible)RestoreWindow();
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
    Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"shutdown.exe"),(op=="off"?"/s":"/r")+" /t 0"){UseShellExecute=false,CreateNoWindow=true});break;
   case "media":{
    byte key;
    switch(Field(req,"key")){
     case "next":key=176;break;
     case "previous":key=177;break;
     case "play":key=179;break;
     case "louder":key=175;break;
     case "quieter":key=174;break;
     case "mute":key=173;break;
     default:return denied;
    }
    keybd_event(key,0,1,UIntPtr.Zero);keybd_event(key,0,3,UIntPtr.Zero);break;
   }
   case "control":
    if(channel==null||Field(req,"stream")!="pad")return denied;
    activeChannel=channel;controller=id;Status();break;
   case "stop":if(id==controller)StopInput();break;
   case "pointer":
    if(channel==null||activeChannel!=channel||id!=controller)return denied;
    MouseAction(req);break;
   default:return Extra(req,op,who,id);
  }
  return new {ok=true};
 }

 [DllImport("user32.dll")]static extern bool LockWorkStation();
 [DllImport("user32.dll")]static extern void mouse_event(uint flags,int x,int y,int data,UIntPtr info);
 [DllImport("user32.dll")]static extern void keybd_event(byte key,byte scan,uint flags,UIntPtr info);
 [StructLayout(LayoutKind.Sequential)]struct Input{public int type;public int alignment;public uint unionStart;public int flags,time;public IntPtr extra,padding;}
 [DllImport("user32.dll")]static extern uint SendInput(uint count,Input[] inputs,int size);
 static int Delta(Map req,string key){return Math.Max(-600,Math.Min(600,Convert.ToInt32(req[key])));}
 [StructLayout(LayoutKind.Sequential)]struct MouseInput{
  public int type,pad,x,y,wheel;public uint flags,time; public UIntPtr extra;
 }
 [DllImport("user32.dll",EntryPoint="SendInput",SetLastError=true)]static extern uint SendMouse(uint count,MouseInput[] inputs,int size);
 static MouseInput Wheel(Map req){return new MouseInput{flags=Field(req,"kind")=="scrollX"?0x1000u:0x0800u,wheel=Delta(req,"y")};}
 static void MouseAction(Map req){
  switch(Field(req,"kind")){
   case "move":mouse_event(1,Delta(req,"x"),Delta(req,"y"),0,UIntPtr.Zero);break;
   case "left":case "right":
    uint flag=Field(req,"kind")=="left"?2u:8u;
    mouse_event(flag,0,0,0,UIntPtr.Zero);mouse_event(flag*2,0,0,0,UIntPtr.Zero);break;
   case "ping":break;
   case "scroll":case "scrollX":
    if(SendMouse(1,new[]{Wheel(req)},Marshal.SizeOf(typeof(MouseInput)))!=1)throw new IOException();
    break;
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
 [STAThread]static void Main(string[] args){
  if(args.Length==1&&args[0]=="--test"){
   if(!Local(IPAddress.Parse("192.168.10.1"))||Local(IPAddress.Parse("8.8.8.8"))||Marshal.SizeOf(typeof(Input))!=40||CleanName("a/b:c")!="abc") Environment.Exit(1);
   return;
  }
  Library();Application.EnableVisualStyles();Application.Run(new Atlas(null,args.Contains("--tray")));
 }
}
