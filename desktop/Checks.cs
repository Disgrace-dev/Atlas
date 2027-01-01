using System;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Threading;
using System.Threading.Tasks;
using System.Text;
using System.Collections.Generic;
using Map=System.Collections.Generic.Dictionary<string,object>;
partial class Atlas{
 void CheckTransport(Map request,bool pad=false){
  var handle=Handle;
  using(var key=RSA.Create()){
   key.KeySize=2048;
   var spec=new CertificateRequest("CN=localhost",key,HashAlgorithmName.SHA256,RSASignaturePadding.Pkcs1);
   using(var generated=spec.CreateSelfSigned(DateTimeOffset.UtcNow.AddMinutes(-1),DateTimeOffset.UtcNow.AddMinutes(10)))
   using(cert=new X509Certificate2(generated.Export(X509ContentType.Pfx))){
    var local=listener=new TcpListener(IPAddress.Loopback,0);
    local.Start(1);
    try{
     var server=Task.Run(()=>{using(var s=local.AcceptTcpClient()) Serve(s,local);});
     var client=Task.Run(()=>{
      using(var c=new TcpClient("127.0.0.1",((IPEndPoint)local.LocalEndpoint).Port))
      using(var stream=new SslStream(c.GetStream(),false,(sender,peer,chain,err)=>peer.GetCertHashString()==cert.GetCertHashString())){
       stream.AuthenticateAsClient("localhost",null,SslProtocols.Tls12,false);
       var bytes=Encoding.UTF8.GetBytes(json.Serialize(request)+"\n");
       stream.Write(bytes,0,bytes.Length);
       using(var r=new StreamReader(stream)){
        if(!r.ReadLine().Contains(pad?"ok":"apps"))throw new Exception("TLS response");
        if(pad){
         var ping=new Map(request){{"kind","ping"}};ping["op"]="pointer";
         for(int i=0;i<3;i++){
          var msg=Encoding.UTF8.GetBytes(json.Serialize(ping)+"\n");
          stream.Write(msg,0,msg.Length);
          if(!r.ReadLine().Contains("ok"))throw new Exception("Pad keepalive");
         }
        }
       }
      }
     });
     var end=DateTime.UtcNow.AddSeconds(12);
     while(!client.IsCompleted&&!server.IsFaulted&&DateTime.UtcNow<end){
      System.Windows.Forms.Application.DoEvents();Thread.Sleep(10);
     }
     if(!Task.WaitAll(new[]{client,server},1500))throw new TimeoutException();
    }finally{local.Stop();}
   }
  }
 }
 internal static void Verify(string path){
  Library();
  using(var a=new Atlas(path)){
   using(var img=new System.Drawing.Bitmap(50,50))using(var g=System.Drawing.Graphics.FromImage(img)){
    foreach(var keyName in symbols.Keys)Symbol(g,keyName,10,10,19,System.Drawing.Color.Blue);
   }
   if(StartupCommand(@"C:\My Apps\AtlasLink.exe")!="\"C:\\My Apps\\AtlasLink.exe\" --tray")throw new Exception("Startup command");
   a.ShowStartup(true);
   if(a.startup.glyph!="verified")throw new Exception("Startup state");
   a.ShowStartup(false);
   a.ShowInTaskbar=false;a.Opacity=0;a.Show();System.Windows.Forms.Application.DoEvents();
   a.network.Text="Сеть    192.168.10.2";
   a.selected=IPAddress.Parse("192.168.10.2");
   a.pin=new string('a',64);
   a.apps["Блокнот"]="demo";a.apps["Калькулятор"]="demo";a.RefreshList();
   a.NewInvite();
   if(!a.ValidInvite(a.challenge)||a.ValidInvite("bad"))throw new Exception("Invalid invitation");
   string first=a.challenge;
   a.NewInvite();
   if(a.ValidInvite(first))throw new Exception("Expired invitation");
   a.qr.Image.Save("build/fixture56.png",System.Drawing.Imaging.ImageFormat.Png);
   File.WriteAllText("build/invite56.txt",a.Invite());
   a.challenge=new string('b',32);
   using(var bitmap=new System.Drawing.Bitmap(a.Width,a.Height)){
    a.DrawToBitmap(bitmap,new System.Drawing.Rectangle(0,0,a.Width,a.Height));bitmap.Save("build/desktop56.png",System.Drawing.Imaging.ImageFormat.Png);
   }
   a.until=DateTime.MinValue;a.Status();
   if(a.ValidInvite(a.challenge))throw new Exception("Expired code");
   var token=new string('b',64);
   var key=Hash(Encoding.ASCII.GetBytes(token));
   var req=new Map{{"op","info"},{"token",token},{"stream","pad"}};
   var channel=new object();
   Action<bool> check=expected=>{
    var answer=a.json.Deserialize<Map>(a.json.Serialize(a.Dispatch(req,channel)));
    if(answer.ContainsKey("error")==expected)throw new Exception("Failed "+req["op"]);
   };
   check(false);
   req["op"]="control";check(false);req["op"]="info";
   a.NewInvite();req["op"]="pair";req["challenge"]=a.challenge;req["name"]="Pixel 9";check(true);check(false);
   if(a.devices[key]!="Pixel 9")throw new Exception("Phone model");
   using(var snap=new System.Drawing.Bitmap(a.Width,a.Height)){
    a.DrawToBitmap(snap,new System.Drawing.Rectangle(0,0,a.Width,a.Height));snap.Save("build/paired510.png",System.Drawing.Imaging.ImageFormat.Png);
   }
   a.apps.Clear();
   req["op"]="info";check(true);a.CheckTransport(req);
   req["op"]="control";a.CheckTransport(req,true);
   System.Windows.Forms.Application.DoEvents();
   if(a.controller!=null)throw new Exception("Channel still active");
   req["op"]="media";req["key"]="invalid";check(false);
   req["op"]="sleepAfter";req["minutes"]="0";check(false);
   req["minutes"]="1441";check(false);
   req["op"]="cancelPower";check(false);
   req["op"]="appVolume";req["level"]="101";check(false);
   req["op"]="control";check(true);
   req["op"]="pointer";req["kind"]="ping";check(true);
   channel=new object();check(false);
   req["op"]="control";check(true);a.EndChannel(channel);
   req["op"]="pointer";check(false);
   foreach(int y in new[]{-120,120}){
    req["kind"]="scrollX";req["y"]=y;var horizontal=Wheel(req);if(horizontal.flags!=4096||horizontal.wheel!=y)throw new Exception("Horizontal scroll");req["kind"]="scroll";var wheel=Wheel(req);
    if(wheel.flags!=2048||wheel.wheel!=y||System.Runtime.InteropServices.Marshal.SizeOf(wheel)!=40)throw new Exception("Wheel input");
   }
   req["op"]="control";check(true);
   req["op"]="stop";check(true);
   req["op"]="pointer";check(false);
   req["op"]="start";req["app"]="unknown";check(false);
   foreach(string op in new[]{"push","pull","clear"}){req["op"]=op;check(false);}
   req["op"]="remove";check(true);
   req["op"]="info";check(false);
   a.SetupTray(false);
   a.NewInvite();
   a.Close();
   if(a.challenge!=null)throw new Exception("Hidden QR still active");
   if(a.Visible||a.IsDisposed)throw new Exception("Close did not hide to tray");
   a.RestoreWindow();
   if(!a.Visible)throw new Exception("Restore failed");
   a.exiting=true;
   a.Close();
   if(!a.IsDisposed)throw new Exception("Exit failed");
  }
 }
}
class Checks{
 [STAThread]static void Main(){
  var path=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString("N"));
  Directory.CreateDirectory(path);
  try{Atlas.Verify(path);Console.WriteLine("AtlasLink and TLS checks passed");}catch(Exception e){Console.WriteLine(e);Environment.ExitCode=1;}
  finally{foreach(var name in new[]{"devices"})File.Delete(Path.Combine(path,name));Directory.Delete(path);}
 }
}
