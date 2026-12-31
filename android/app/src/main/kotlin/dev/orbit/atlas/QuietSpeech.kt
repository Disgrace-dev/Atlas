package dev.orbit.atlas

import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream
import kotlin.math.sqrt
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer

// A single worker owns both native objects. Only control flags cross threads.
class QuietSpeech(private val context: Context, private val emit: (String, Any) -> Unit) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var model: Model? = null
    @Volatile private var generation = 0
    @Volatile private var finish = false
    val active get() = generation % 2 != 0
    fun cancel() { if (active) generation++ }
    fun stop() { finish = true }
    fun close() {
        cancel()
        worker.execute { model?.close(); model = null }
        worker.shutdown()
    }
    @Synchronized fun load(): Model {
        model?.let { return it }
        val root = context.noBackupFilesDir
        val folder = File(root,"vosk-model-small-ru-0.22")
        val marker = File(folder,".complete")
        if (!marker.exists()) {
            ZipInputStream(context.assets.open("ru.zip")).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (entry.isDirectory) continue
                    val dest = File(root,entry.name)
                    require(dest.canonicalPath.startsWith(folder.canonicalPath + "/"))
                    dest.parentFile!!.mkdirs()
                    dest.outputStream().use { zip.copyTo(it) }
                }
            }
            marker.createNewFile()
        }
        return Model(folder.path).also { model = it }
    }

    @android.annotation.SuppressLint("MissingPermission")
    fun start(pause:Int=1,denoise:Boolean=true) {
        cancel()
        val id = ++generation
        finish = false
        fun post(name: String, data: Any) {
            main.post {
                if (generation == id) {
                    if (name == "failure" || name == "final") cancel()
                    emit(name,data)
                }
            }
        }
        worker.execute {
            try {
                val local = load()
                if (generation != id) return@execute
                Recognizer(local,16000f).use { decoder ->
                    val mono = AudioFormat.CHANNEL_IN_MONO
                    val pcm = AudioFormat.ENCODING_PCM_16BIT
                    val min = AudioRecord.getMinBufferSize(16000,mono,pcm)
                    require(min > 0)
                    val mic = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION,
                        16000,mono,pcm,maxOf(min*2,16000))
                    val suppressor=runCatching{if(denoise && android.media.audiofx.NoiseSuppressor.isAvailable())android.media.audiofx.NoiseSuppressor.create(mic.audioSessionId)?.apply{enabled=true} else null}.getOrNull()
                    try {
                        if (generation != id) return@execute
                        mic.startRecording()
                        check(mic.recordingState == AudioRecord.RECORDSTATE_RECORDING)
                        post("ready",true)
                        val buf = ShortArray(1280)
                        var total = 0
                        var partial = ""
                        var result = ""
                        var grace=0
                        val pending=mutableListOf<String>()
                        while (generation == id && !finish && total < 16000*60) {
                            val n = mic.read(buf,0,buf.size)
                            check(n > 0)
                            total += n
                            var sum = 0.0
                            for (i in 0 until n) sum += buf[i].toDouble() * buf[i]
                            val bands=listOf(200.0,720.0,2100.0).map{freq->
                                var re=0.0;var im=0.0
                                for(i in 0 until n){val phase=i*freq*2*Math.PI/16000;re+=buf[i]*kotlin.math.cos(phase);im+=buf[i]*kotlin.math.sin(phase)}
                                (sqrt(re*re+im*im)/(n*90)).coerceAtMost(1.0)
                            }
                            post("bands",bands)
                            post("level", (sqrt(sum/n)/220).coerceAtMost(10.0))
                            if (decoder.acceptWaveForm(buf,n)) {
                                result = JSONObject(decoder.result).optString("text").trim()
                                if(result.isNotEmpty()){
                                    if(pause==0|| (pause==1 && !Regex("(?:^| )(и|или|но|чтобы|потому что|через|для|в|на|к|с|а)$").containsMatchIn(result)))break
                                    pending.add(result)
                                    result=""
                                    partial=""
                                    grace=total+if(pause==2)28000 else 16000
                                }
                            } else {
                                val next = JSONObject(decoder.partialResult).optString("partial")
                                if (next != partial) {
                                    partial = next
                                    post("partial",next)
                                }
                            }
                            if(grace>0 && total>=grace && partial.isEmpty())break
                            if (total >= 16000*9 && partial.isEmpty()&&grace==0) break
                        }
                        if (generation != id) return@execute
                        mic.stop()
                        post("processing",true)
                        if (result.isEmpty()) result = JSONObject(decoder.finalResult).optString("text").trim()
                        result=(pending+result).joinToString(" ").trim()
                        if (result.isEmpty()) post("failure","Не расслышал. Попробуй ещё раз")
                        else post("final", result)
                    } finally { runCatching{suppressor?.release()};mic.release() }
                }
            } catch (_: Exception) {
                post("failure","Тихий ввод недоступен. Проверь микрофон или выбери системный ввод в настройках.")
            } catch (_: LinkageError) {
                post("failure","Выбери системный ввод в настройках Атласа")
            }
        }
    }
}
