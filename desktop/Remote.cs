using System;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Diagnostics;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Atlas {
 DateTime powerAt;
 string powerOwner;
 readonly Chip cancelPower=new Chip();
 [DllImport("kernel32.dll")]static extern bool GetSystemTimes(out long idle,out long kernel,out long user);
 [DllImport("kernel32.dll")]static extern bool GlobalMemoryStatusEx([In,Out] uint[] memory);
 long lastTotal,lastIdle;
 int cpu=-1;
 void CpuSample(){
  long idle,kernel,user;
  if(!GetSystemTimes(out idle,out kernel,out user))return;
  long total=kernel+user;
  if(lastTotal>0&&total>lastTotal)cpu=(int)Math.Max(0,100-100*(idle-lastIdle)/(total-lastTotal));
  lastTotal=total;lastIdle=idle;
 }
 static string Gpu(){
  try{
   var category=new PerformanceCounterCategory("GPU Engine");
   var names=category.GetInstanceNames().Where(n=>n.Contains("engtype_3D")).Take(128).ToArray();
   if(names.Length==0)return "нет данных";
   var counters=new System.Collections.Generic.List<PerformanceCounter>();
   try{
    foreach(var n in names){
     var counter=new PerformanceCounter("GPU Engine","Utilization Percentage",n,true);
     counters.Add(counter);counter.NextValue();
    }
    System.Threading.Thread.Sleep(250);
    return Math.Min(100,Math.Round(counters.Sum(c=>c.NextValue())))+"%";
   }finally{foreach(var counter in counters)counter.Dispose();}
  }catch{return "нет данных";}
 }
 object LoadInfo(){
  var mem=new uint[16];mem[0]=64;
  var ram=GlobalMemoryStatusEx(mem)?mem[1]+"%":"нет данных";
  return new {summary="Процессор · "+(cpu<0?"измеряю":cpu+"%")+"\nПамять · "+ram+"\nГрафика 3D · "+Gpu()};
 }
 void PowerTick(){
  CpuSample();
  if(powerOwner==null)return;
  if(!devices.ContainsKey(powerOwner)){powerOwner=null;return;}
  if(DateTime.UtcNow<powerAt)return;
  powerOwner=null;
  try{Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"shutdown.exe"),"/s /t 0"){UseShellExecute=false,CreateNoWindow=true});}
  catch{MessageBox.Show(this,"Не удалось выключить ПК.","Атлас");}
 }
 static bool Minutes(string value,out int m){return int.TryParse(value,out m)&&m>=1&&m<=1440;}
 object Extra(Map req,string op,string who,string id){
  var denied=new {error="Действие не разрешено"};
  switch(op){
   case "performance":return LoadInfo();
   case "sleepAfter":{
    int minutes;
    if(!Minutes(Field(req,"minutes"),out minutes))return denied;
    if(!Yes(who+" · Выключить ПК через "+minutes+" мин.?\nЗакрытие AtlasLink отменит таймер.")||!devices.ContainsKey(id))return denied;
    powerAt=DateTime.UtcNow.AddMinutes(minutes);powerOwner=id;Status();break;
   }
   case "cancelPower":
    if(powerOwner!=id)return new {error="У этого телефона нет активного таймера"};
    powerOwner=null;Status();break;
   case "screen":{
    if(!Yes(who+" · Отправить один снимок основного экрана на этот телефон?\nПроверьте, что на экране нет личных данных.")||!devices.ContainsKey(id))return denied;
    var area=Screen.PrimaryScreen.Bounds;
    if((long)area.Width*area.Height>36000000)return new {error="Слишком большое разрешение"};
    using(var bitmap=new Bitmap(area.Width,area.Height))
    using(var g=Graphics.FromImage(bitmap))
    using(var bytes=new MemoryStream()){
     g.CopyFromScreen(area.Location,Point.Empty,area.Size);
     bitmap.Save(bytes,System.Drawing.Imaging.ImageFormat.Jpeg);
     if(bytes.Length>FileMax)return new {error="Снимок больше 12 МБ"};
     return new {data=Convert.ToBase64String(bytes.ToArray())};
    }
   }
   case "switch":case "nextSlide":case "prevSlide":{
    if(controller!=id||DateTime.UtcNow>=controlUntil){
     if(!Yes(who+" · Разрешить ввод, смену окон и слайдов на 5 минут?")||!devices.ContainsKey(id))return denied;
     controller=id;controlUntil=DateTime.UtcNow.AddMinutes(5);Status();
    }
    if(op=="switch"){keybd_event(18,0,0,UIntPtr.Zero);keybd_event(9,0,0,UIntPtr.Zero);keybd_event(9,0,2,UIntPtr.Zero);keybd_event(18,0,2,UIntPtr.Zero);}
    else{byte key=op=="nextSlide"?(byte)34:(byte)33;keybd_event(key,0,1,UIntPtr.Zero);keybd_event(key,0,3,UIntPtr.Zero);}
    break;
   }
   case "appVolume":{
    string path;
    int level;
    if(!int.TryParse(Field(req,"level"),out level)||level<0||level>100||!apps.TryGetValue(Field(req,"app"),out path))return denied;
    if(!Mix(path,level/100f))return new {error="Нет активной аудиосессии программы на основном устройстве"};
    break;
   }
   default:return denied;
  }
  return new {ok=true};
 }
 // Windows Core Audio. Preserve native vtable order for the methods we don't use.
 [ComImport,Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Devices{void Skip();void Default(int flow,int role,out Device output);}
 [ComImport,Guid("D666063F-1587-4E43-81F1-B948E807363F"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Device{void Activate(ref Guid iid,int flags,IntPtr args,[MarshalAs(UnmanagedType.IUnknown)]out object manager);}
 [ComImport,Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Mixer{void Skip();void Skip2();void Sessions(out Sessions result);}
 [ComImport,Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Sessions{void Count(out int count);void At(int i,[MarshalAs(UnmanagedType.IUnknown)]out object session);}
 [ComImport,Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Session{void A();void B();void C();void D();void E();void F();void G();void H();void I();void J();void K();void ProcessId(out int pid);}
 [ComImport,Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface Volume{void Level(float level,ref Guid context);}
 static bool Mix(string path,float level){
  var devices=(Devices)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")));
  Device output=null;object mixer=null;Sessions sessions=null;
  try{
   devices.Default(0,1,out output);
   Guid iid=typeof(Mixer).GUID,context=Guid.Empty;
   output.Activate(ref iid,23,IntPtr.Zero,out mixer);
   ((Mixer)mixer).Sessions(out sessions);
   int count;sessions.Count(out count);bool found=false;
   for(int i=0;i<count;i++){
    object session=null;
    try{
     sessions.At(i,out session);int pid;((Session)session).ProcessId(out pid);
     if(pid<=0)continue;
     using(var process=Process.GetProcessById(pid)){
      if(!string.Equals(path,process.MainModule.FileName,StringComparison.OrdinalIgnoreCase))continue;
      ((Volume)session).Level(level,ref context);found=true;
     }
    }catch(Exception){continue;}
    finally{if(session!=null)Marshal.ReleaseComObject(session);}
   }
   return found;
  }finally{foreach(var obj in new object[]{sessions,mixer,output,devices})if(obj!=null)Marshal.ReleaseComObject(obj);}
 }
}
