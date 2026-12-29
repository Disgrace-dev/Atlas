import {createHash} from 'node:crypto';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
const root=new URL('../android/app/voice/',import.meta.url);
await mkdir(new URL('model/',root),{recursive:true});
for(const [name,url,hash] of [
 ['model/ru.zip','https://alphacephei.com/vosk/models/vosk-model-small-ru-0.22.zip','961D5FF98A17F4AA6DE69864D0AA71FA5BAC682301D2B5D17A3F24C5C99A46D4'],
 ['vosk.aar','https://repo.maven.apache.org/maven2/com/alphacephei/vosk-android/0.3.75/vosk-android-0.3.75.aar','AB2F8B91AC8051561AA325546B35FED9A68B36B8121BAC5C6FB927525C4ADFAD'],
 ['jna.aar','https://repo.maven.apache.org/maven2/net/java/dev/jna/jna/5.18.1/jna-5.18.1.aar','7F053E3EC99E14DD71259C82C1C8A02738D64A13C31226B2ACC170F3060951E0']
]){
 const target=new URL(name,root);
 const valid=data=>createHash('sha256').update(data).digest('hex').toUpperCase()===hash;
 if(await readFile(target).then(valid,()=>false))continue;
 const res=await fetch(url);
 const data=Buffer.from(await res.arrayBuffer());
 if(!res.ok||!valid(data))throw Error('Check download: '+name);
 await writeFile(target,data);
}
