package com.vinyapps.vixya_app

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.io.File

/**
 * Grava a tela enquanto a pessoa usa outro app, e para quando ela volta ao Vixya. Sem som: a voz e a música do vídeo
 * entram no servidor. O aviso fixo é exigência do Android, e tocar nele também volta (e para).
 */
class Gravador : Service() {
    private var projecao: MediaProjection? = null
    private var tela: VirtualDisplay? = null
    private var gravador: MediaRecorder? = null
    private lateinit var arquivo: File
    private var comecou = 0L
    private var saiu = 0L

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        if (i == null || gravador != null) return START_NOT_STICKY
        val voltar = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val aviso = Avisos.montar(this, Avisos.ANDAMENTO, i.getStringExtra("titulo")!!, i.getStringExtra("texto")!!, voltar)
            .setOngoing(true).setShowWhen(true).setUsesChronometer(true).setCategory(Notification.CATEGORY_PROGRESS).build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(Avisos.ID_GRAVADOR, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(Avisos.ID_GRAVADOR, aviso)
        }
        atual = this
        arquivo = File(i.getStringExtra("destino")!!)
        // a de antes já foi enviada, ou a pessoa não gostou: gravação de tela pesa, e não pode ir juntando
        arquivo.parentFile?.listFiles { f -> f.name.startsWith("tela_") }?.forEach { it.delete() }
        val deu = runCatching { comecar(i) }.onFailure { Log.e("Vixya", "a gravação não começou", it) }.isSuccess
        if (deu) aoComecar?.invoke() else terminar(null)
        return START_NOT_STICKY
    }

    private fun comecar(i: Intent) {
        @Suppress("DEPRECATION")
        val permissao = i.getParcelableExtra<Intent>("permissao")!!
        val p = getSystemService(MediaProjectionManager::class.java).getMediaProjection(i.getIntExtra("codigo", 0), permissao)!!
        projecao = p
        // a pessoa parou pelo botão do Android, ou a tela foi bloqueada
        p.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() = parar()
        }, Handler(Looper.getMainLooper()))
        val (l, a, dpi) = listOf("l", "a", "dpi").map { i.getIntExtra(it, 0) }
        var erro: Throwable? = null
        for (lado in listOf(1080, 720)) { // nem todo aparelho grava em Full HD em pé
            val escala = minOf(1.0, lado.toDouble() / minOf(l, a))
            val w = (l * escala).toInt() / 2 * 2
            val h = (a * escala).toInt() / 2 * 2
            val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(this) else @Suppress("DEPRECATION") MediaRecorder()
            erro = runCatching {
                r.setVideoSource(MediaRecorder.VideoSource.SURFACE)
                r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                r.setVideoEncoder(MediaRecorder.VideoEncoder.H264)
                r.setVideoSize(w, h)
                r.setVideoFrameRate(30)
                r.setVideoEncodingBitRate(if (lado == 1080) 12_000_000 else 6_000_000)
                r.setOutputFile(arquivo.path)
                r.prepare()
                // o Android 14 só deixa criar uma tela por permissão: na segunda tentativa, a mesma muda de tamanho
                val t = tela
                if (t == null) {
                    tela = p.createVirtualDisplay("vixya", w, h, dpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, r.surface, null, null)
                } else {
                    t.resize(w, h, dpi)
                    t.surface = r.surface
                }
                r.start()
            }.exceptionOrNull()
            if (erro == null) {
                gravador = r
                comecou = SystemClock.elapsedRealtime()
                return
            }
            r.release()
        }
        throw erro!!
    }

    /** O Vixya sumiu da tela: é daqui que a gravação interessa. */
    fun sumiu() {
        if (saiu == 0L) saiu = SystemClock.elapsedRealtime()
    }

    fun parar() {
        val r = gravador ?: return
        gravador = null
        val deu = runCatching { r.stop() }.isSuccess // sem nenhum quadro, o Android lança erro aqui
        r.release()
        terminar(if (deu) arquivo else null)
    }

    private fun terminar(f: File?) {
        tela?.release()
        projecao?.stop()
        atual = null
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
        aoTerminar?.invoke(f, if (saiu > comecou) (saiu - comecou) / 1000.0 else 0.0)
    }

    companion object {
        var atual: Gravador? = null
            private set
        var aoComecar: (() -> Unit)? = null
        var aoTerminar: ((File?, Double) -> Unit)? = null
    }
}
