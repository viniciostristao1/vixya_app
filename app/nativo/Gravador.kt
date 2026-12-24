package com.vinyapps.vixya_app

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import java.io.File
import kotlin.concurrent.thread

/**
 * Grava a tela enquanto a pessoa usa o celular, e para quando ela volta ao Vixya ou toca no aviso fixo, que o Android
 * exige. No vídeo de um app vai sem som, porque a voz e a música entram no servidor; nas outras gravações, com o [Som].
 */
class Gravador : Service() {
    private val principal = Handler(Looper.getMainLooper())
    private var projecao: MediaProjection? = null
    private var tela: VirtualDisplay? = null
    private var superficie: Surface? = null
    private var imagem: Faixa? = null
    private var filme: Filme? = null
    private var som: Som? = null
    private val trabalhos = mutableListOf<Thread>()
    private var comecou = 0L
    private var saiu = 0L
    @Volatile private var parando = false

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        if (i == null || atual != null) return START_NOT_STICKY
        val comSom = i.getBooleanExtra("som", false)
        val voltar = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val aviso = Avisos.montar(this, Avisos.ANDAMENTO, i.getStringExtra("titulo")!!, i.getStringExtra("texto")!!, voltar)
            .setOngoing(true).setShowWhen(true).setUsesChronometer(true).setCategory(Notification.CATEGORY_PROGRESS).build()
        if (Build.VERSION.SDK_INT >= 29) {
            val ouvir = if (comSom && Build.VERSION.SDK_INT >= 30) ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE else 0
            startForeground(Avisos.ID_GRAVADOR, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION or ouvir)
        } else {
            startForeground(Avisos.ID_GRAVADOR, aviso)
        }
        atual = this
        val deu = runCatching { comecar(i, comSom) }.onFailure { Log.e("Vixya", "a gravação não começou", it) }.isSuccess
        if (deu) aoComecar?.invoke() else parar()
        return START_NOT_STICKY
    }

    private fun comecar(i: Intent, comSom: Boolean) {
        @Suppress("DEPRECATION")
        val permissao = i.getParcelableExtra<Intent>("permissao")!!
        val p = getSystemService(MediaProjectionManager::class.java).getMediaProjection(i.getIntExtra("codigo", 0), permissao)!!
        projecao = p
        // a pessoa parou pelo botão do Android, ou a tela foi bloqueada
        p.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() = parar()
        }, principal)
        val destino = i.getStringExtra("destino")
        // a de antes já foi enviada, ou a pessoa não gostou: gravação de tela pesa, e não pode ir juntando
        destino?.let { File(it).parentFile }?.listFiles { f -> f.name.startsWith("tela_") }?.forEach { it.delete() }
        val f = Filme(this, destino, if (comSom) 2 else 1)
        filme = f
        val (l, a, dpi) = listOf("l", "a", "dpi").map { i.getIntExtra(it, 0) }
        // nem todo aparelho grava em Full HD em pé; o vídeo de um app merece mais detalhe que uma chamada de uma hora
        val (w, h) = listOf(1080, 720).firstNotNullOf { lado -> ligarImagem(f, l, a, lado, if (destino == null) .1 else .15) }
        if (comSom) som = Som(this, p, f) { parando }
        trabalhos += thread { escreverImagem() }
        som?.let { s ->
            trabalhos += thread {
                runCatching { s.gravar() }.onFailure {
                    Log.e("Vixya", "a gravação ficou sem som", it)
                    runCatching { f.faixa(null) } // se ele nem começou, a imagem não fica à espera
                }
            }
        }
        // por último, com tudo já funcionando: o Android 14 só deixa criar uma tela por permissão
        tela = p.createVirtualDisplay("vixya", w, h, dpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, superficie, null, null)
        comecou = SystemClock.elapsedRealtime()
    }

    /** Liga o codificador com o lado menor em [lado] pixels. Devolve a medida, ou null se o aparelho não dá conta. */
    private fun ligarImagem(filme: Filme, l: Int, a: Int, lado: Int, peso: Double): Pair<Int, Int>? {
        val escala = minOf(1.0, lado.toDouble() / minOf(l, a))
        val w = (l * escala).toInt() / 8 * 8
        val h = (a * escala).toInt() / 8 * 8
        val f = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, (w * h * 30 * peso).toInt())
            setInteger(MediaFormat.KEY_FRAME_RATE, 30)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1) // cortar depois fica rápido
            setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 100_000) // tela parada também é vídeo
            if (Build.VERSION.SDK_INT >= 29) setFloat(MediaFormat.KEY_MAX_FPS_TO_ENCODER, 30f)
        }
        val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        return runCatching {
            c.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            superficie = c.createInputSurface()
            c.start()
            imagem = Faixa(c, filme)
            w to h
        }.onFailure { c.release() }.getOrNull()
    }

    /** Até o codificador dizer que acabou; se ele não responder em 2 segundos ao pedido de parar, segue sem ele. */
    private fun escreverImagem() {
        var voltas = 0
        var prazo = 20
        val deu = runCatching {
            while (imagem!!.escoar(100_000)) {
                if (parando && prazo-- == 0) break
                if (++voltas % 100 == 0 && filesDir.usableSpace < POUCO) principal.post { parar() }
            }
        }
        deu.onFailure {
            Log.e("Vixya", "a gravação parou sozinha", it)
            principal.post { parar() }
        }
    }

    /** O Vixya sumiu da tela: é daqui que a gravação interessa. */
    fun sumiu() {
        if (saiu == 0L) saiu = SystemClock.elapsedRealtime()
    }

    fun parar() {
        if (parando) return
        parando = true
        thread {
            runCatching { imagem?.codec?.signalEndOfInputStream() }
            trabalhos.forEach { it.join(5000) }
            val deu = filme?.fechar() == true
            principal.post { terminar(deu) }
        }
    }

    private fun terminar(deu: Boolean) {
        tela?.release()
        projecao?.stop()
        imagem?.soltar()
        superficie?.release()
        atual = null
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
        val util = if (saiu > comecou) (saiu - comecou) / 1000.0 else 0.0
        aoTerminar?.invoke(if (deu) mapOf("uri" to filme!!.endereco, "util" to util, "calado" to (som?.calado == true)) else null)
    }

    override fun onDestroy() = parar()

    companion object {
        private const val POUCO = 300_000_000L // com menos bytes livres que isto, para e guarda o que já tem

        var atual: Gravador? = null
            private set
        var aoComecar: (() -> Unit)? = null
        var aoTerminar: ((Map<String, Any>?) -> Unit)? = null
    }
}
