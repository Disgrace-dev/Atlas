import {iconToCubics,buildPlan,resampleIcon,allocOutputs,interpPolar} from 'morphicons';
import * as icons from 'lucide';
import fs from 'node:fs';
const names={snow:'Snowflake',flower:'Flower2',person:'UserRound',tree:'TreeDeciduous',leaf:'Leaf',reply:'Reply',pin:'Pin',search:'Search',link:'Link2',memory:'BookOpen',done:'Check',ring:'Circle',verified:'CircleCheck',calendar:'CalendarDays',camera:'Camera',storage:'Folder',random:'Dices',share:'Share2',apps:'Smartphone',music:'Music',speaker_slash:'VolumeX',speaker_1:'Volume1',speaker_2:'Volume2',trash:'Trash2',xmark_circle:'CircleX',mic_off:'MicOff',exclamationmark_circle:'CircleAlert',stop_circle:'CircleStop',lock:'KeyRound',eye:'Eye',eye_slash:'EyeOff',timer:'Timer',battery_charging:'BatteryCharging',alarm:'AlarmClock',location:'MapPin',bolt:'Zap',waveform:'AudioLines',doc_on_doc:'Copy',slider_horizontal_3:'SlidersHorizontal',photo:'Image',stop_fill:'Square',arrow_up:'ArrowUp',mic_fill:'Mic',text_quote:'Quote',chevron_down:'ChevronDown',add:'Plus',file:'FileText',attach:'Paperclip',sun:'Sun',moon:'Moon',system:'Monitor',menu:'Menu',close:'X',past:'History',basket:'ShoppingBasket',checklist:'ListChecks',note:'NotebookPen',habit:'Target',bell:'BellRing',keyboard:'Keyboard',backspace:'Delete',enter:'CornerDownLeft',touchpad:'Touchpad',mouse:'MousePointer2',grid:'LayoutGrid',power:'Power',restart:'RotateCw',padlock:'LockKeyhole',upload:'Upload',download:'Download',disconnect:'Unplug',wifi:'Wifi',qr:'QrCode',window:'PanelsTopLeft',activity:'Activity',tray:'PanelBottomClose',arrow_down:'ArrowDown',forward:'ChevronRight',previous:'ChevronLeft',send:'Send',edit:'Pencil',slideshow:'Presentation',screen:'ScanLine',play:'Play',globe:'Globe',minus:'Minus',exit:'LogOut',refresh:'RefreshCw',unlink:'Unlink',expand:'Maximize2'};
const json=x=>JSON.stringify(x,(_,v)=>typeof v==='number'?Math.round(v*1000)/1000:v);
let str='// Lucide 1.96.0 converted with Morphicons 2.0.2. See assets/*LICENSE.txt.\n// ignore_for_file: constant_identifier_names\n// dart format off\nabstract final class I {\n';
for(const [k,v] of Object.entries(names)){
 if(!icons[v])throw Error(v);
 str+='static const '+k+'='+json(k)+';\n';
}
str+='}\nconst paths=<String,List<List<double>>>{\n';
for(const [k,v] of Object.entries(names)){
 str+=json(k)+':'+json(iconToCubics(icons[v]).map(s=>[s.closed?1:0,...s.pts]))+',\n';
}
str+='};\nconst transitions=<String,List<List<List<double>>>>{\n';
for(const [a,b] of [['ring','verified'],['menu','close'],['menu','memory'],['menu','speaker_2'],['menu','speaker_slash'],['menu','trash'],['doc_on_doc','done'],['attach','close'],['attach','camera'],['attach','photo'],['attach','file'],['speaker_1','speaker_slash'],['speaker_2','speaker_slash'],['eye','eye_slash'],['mic_fill','arrow_up'],['arrow_up','stop_fill'],['mic_fill','stop_fill'],['stop_circle','speaker_2'],['speaker_2','waveform'],['menu','calendar'],['keyboard','close'],['play','done']]){
 const plan=buildPlan(...[a,b].map(k=>resampleIcon(icons[names[k]],20)));
 const out=allocOutputs(plan);
 const frames=Array.from({length:13},(_,i)=>{interpPolar(plan,i/12,out);return out.map((p,j)=>[plan.items[j].closed?1:0,...p])});
 str+=json(a+'>'+b)+':'+json(frames)+',\n';
}
fs.writeFileSync('lib/symbols.dart',str+'};\n');
const desktop=['minus','exit','refresh','unlink','expand','window','keyboard','touchpad','grid','apps','system','wifi','qr','add','trash','disconnect','tray','close','lock','power','chevron_down','verified','timer','play','stop_circle','restart','activity'];
fs.writeFileSync('desktop/icons.json',json(Object.fromEntries(desktop.map(k=>[k,iconToCubics(icons[names[k]]).map(s=>[s.closed?1:0,...s.pts])]))));
