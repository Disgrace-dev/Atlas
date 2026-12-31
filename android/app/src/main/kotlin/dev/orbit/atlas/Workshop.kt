package dev.orbit.atlas

import android.content.*
import android.graphics.*
import android.graphics.pdf.*
import android.media.*
import android.net.Uri
import android.provider.*
import java.io.*
import java.nio.ByteOrder
import java.util.zip.*
import org.json.JSONObject
import org.vosk.*

class Workshop(val c:Context){
    val cr=c.contentResolver
    fun name(u:Uri)=cr.query(u,arrayOf("_display_name"),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?.replace(Regex("[^\\p{L}0-9._ -]"),"_")?.take(100)?:"file"
    fun stream(u:Uri)=requireNotNull(cr.openInputStream(u))
    private fun copy(input:InputStream,out:OutputStream,left:Long):Long{
        var n=0L
        val b=ByteArray(65536)
        while(true){
            val count=input.read(b)
            if(count<0)return n
            n+=count
            require(n<=left)
            out.write(b,0,count)
        }
    }
    fun duplicates(files:List<Uri>):String{
        require(files.size>1)
        val groups=files.distinct().groupBy{u->
            val digest=java.security.MessageDigest.getInstance("SHA-256")
            stream(u).use{input->
                val b=ByteArray(65536)
                var n=0L
                while(true){val r=input.read(b);if(r<0)break;n+=r;require(n<=64000000);digest.update(b,0,r)}
            }
            digest.digest().toList()
        }
        return groups.values.filter{it.size>1}.joinToString("\n"){it.joinToString(" = "){u->name(u)}}.ifBlank{"Среди выбранных фото точных копий нет."}
    }
    fun pack(files:List<Uri>,dest:File){
        ZipOutputStream(dest.outputStream().buffered()).use{z->
            var left=128000000L
            files.forEachIndexed{i,u->
                z.putNextEntry(ZipEntry("${i+1}-"+name(u)))
                left-=stream(u).use{copy(it,z,left)}
                z.closeEntry()
            }
        }
    }
    fun unpack(u:Uri,tree:Uri):String{
        val parent=DocumentsContract.buildDocumentUriUsingTree(tree,DocumentsContract.getTreeDocumentId(tree))
        var count=0
        var left=128000000L
        val root=requireNotNull(DocumentsContract.createDocument(cr,parent,DocumentsContract.Document.MIME_TYPE_DIR,"Atlas-"+System.currentTimeMillis()))
        try{
            val dirs=mutableMapOf("" to root)
            val seen=mutableSetOf<String>()
            ZipInputStream(stream(u).buffered()).use{z->
                while(true){
                    val entry=z.nextEntry?:break
                    val path=entry.name.trimEnd('/')
                    val parts=path.split('/')
                    require(seen.size<200&&seen.add(path)&&parts.size<=10&&parts.all{it.isNotBlank()&&it.length<=120&&it!="."&&it!=".."&&'\\' !in it&&':' !in it&&it.none{v->v.code<32}})
                    var dir=root
                    var key=""
                    for(part in parts.dropLast(if(entry.isDirectory)0 else 1)){
                        key+="/"+part
                        dir=dirs.getOrPut(key){requireNotNull(DocumentsContract.createDocument(cr,dir,DocumentsContract.Document.MIME_TYPE_DIR,part))}
                    }
                    if(entry.isDirectory){require(z.read()==-1);continue}
                    val file=requireNotNull(DocumentsContract.createDocument(cr,dir,"application/octet-stream",parts.last()))
                    left-=requireNotNull(cr.openOutputStream(file)).use{copy(z,it,left)}
                    count++
                }
            }
            require(count>0)
            return "Распаковано файлов — $count."
        }catch(e:Exception){runCatching{DocumentsContract.deleteDocument(cr,root)};throw e}
    }
    fun merge(files:List<Uri>,dest:File){
        require(files.size>=2)
        var page=0
        val doc=PdfDocument()
        try{
            for(u in files)PdfRenderer(requireNotNull(cr.openFileDescriptor(u,"r"))).use{pdf->
                require(pdf.pageCount+page<=30)
                for(i in 0 until pdf.pageCount)pdf.openPage(i).use{p->
                    val scale=1400f/maxOf(p.width,p.height)
                    val b=Bitmap.createBitmap(maxOf(1,(p.width*scale).toInt()),maxOf(1,(p.height*scale).toInt()),Bitmap.Config.ARGB_8888)
                    b.eraseColor(Color.WHITE)
                    p.render(b,null,null,PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                    val out=doc.startPage(PdfDocument.PageInfo.Builder(b.width,b.height,++page).create())
                    out.canvas.drawBitmap(b,0f,0f,null)
                    doc.finishPage(out)
                    b.recycle()
                }
            }
            dest.outputStream().use{doc.writeTo(it)}
        }finally{doc.close()}
    }
    fun contacts(dest:File){
        val contacts=ContactsContract.Contacts.CONTENT_URI
        dest.outputStream().buffered().use{out->
            var left=64000000L
            requireNotNull(cr.query(contacts,arrayOf("lookup"),null,null,null)).use{rows->
                while(rows.moveToNext()){
                    val uri=Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_VCARD_URI,rows.getString(0))
                    left-=stream(uri).use{copy(it,out,left)}
                }
            }
        }
        require(dest.length()>0)
    }
    fun speech(u:Uri,model:Model,subtitle:Boolean,file:File){
        val extractor=MediaExtractor()
        fun time(t:Double):String{
            val n=(t*1000).toLong()
            return String.format(java.util.Locale.US,"%02d:%02d:%02d,%03d",n/3600000,n/60000%60,n/1000%60,n%1000)
        }
        var n=0
        file.bufferedWriter().use{out->
            fun append(json:String){
                val words=JSONObject(json).optJSONArray("result")?:return
                for(chunk in (0 until words.length()).chunked(8)){
                    if(subtitle)out.appendLine((++n).toString()).appendLine(time(words.getJSONObject(chunk.first()).getDouble("start"))+" --> "+time(words.getJSONObject(chunk.last()).getDouble("end")))
                    out.appendLine(chunk.joinToString(" "){words.getJSONObject(it).getString("word")})
                    if(subtitle)out.appendLine()
                }
            }
            try{
                extractor.setDataSource(c,u,null)
                val idx=(0 until extractor.trackCount).first{extractor.getTrackFormat(it).getString("mime")!!.startsWith("audio/")}
                extractor.selectTrack(idx)
                val fmt=extractor.getTrackFormat(idx)
                require(!fmt.containsKey("durationUs")||fmt.getLong("durationUs")<=900000000)
                val codec=MediaCodec.createDecoderByType(fmt.getString("mime")!!)
                try{
                    codec.configure(fmt,null,null,0)
                    codec.start()
                    val info=MediaCodec.BufferInfo()
                    var ended=false
                    var phase=0
                    val deadline=android.os.SystemClock.elapsedRealtime()+600000
                    Recognizer(model,16000f).use{rec->
                        rec.setWords(true)
                        while(true){
                            require(android.os.SystemClock.elapsedRealtime()<deadline)
                            if(!ended){
                                val id=codec.dequeueInputBuffer(5000)
                                if(id>=0){
                                    val len=extractor.readSampleData(codec.getInputBuffer(id)!!,0)
                                    ended=len<0
                                    codec.queueInputBuffer(id,0,maxOf(len,0),maxOf(0L,extractor.sampleTime),if(ended)4 else 0)
                                    if(!ended)extractor.advance()
                                }
                            }
                            val id=codec.dequeueOutputBuffer(info,5000)
                            if(id<0)continue
                            if(info.size>0){
                                val f=codec.outputFormat
                                val rate=f.getInteger("sample-rate")
                                val channels=f.getInteger("channel-count")
                                require(rate in 8000..192000&&channels in 1..8&&(!f.containsKey("pcm-encoding")||f.getInteger("pcm-encoding")==2))
                                val buf=codec.getOutputBuffer(id)!!.order(ByteOrder.LITTLE_ENDIAN)
                                val mono=ShortArray(info.size+4)
                                var j=0
                                while(buf.remaining()>=2*channels){
                                    var sum=0
                                    repeat(channels){sum+=buf.short}
                                    phase+=16000
                                    while(phase>=rate){mono[j++]=(sum/channels).toShort();phase-=rate}
                                }
                                if(j>0&&rec.acceptWaveForm(mono,j))append(rec.result)
                            }
                            codec.releaseOutputBuffer(id,false)
                            if(info.flags and 4!=0)break
                        }
                        append(rec.finalResult)
                    }
                }finally{codec.release()}
            }finally{extractor.release()}
        }
        require(file.length()>0)
    }
}