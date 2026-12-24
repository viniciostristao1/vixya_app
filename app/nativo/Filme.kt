package com.vinyapps.vixya_app

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.provider.MediaStore
import java.io.File
import java.nio.ByteBuffer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * O arquivo de uma gravação, escrito enquanto ela acontece: em [destino] ou, sem ele, direto na galeria (uma chamada de
 * uma hora não caberia duas vezes no celular). Só começa quando todas as faixas disseram o formato; quem chega antes espera.
 */
class Filme(private val c: Context, private val destino: String?, faixas: Int) {
    private val naGaleria: Uri? = if (destino != null) null else c.contentResolver.insert(
        MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
        ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, SimpleDateFormat("'Tela' dd-MM-yyyy HH'h'mm'm'ss'.mp4'", Locale.ROOT).format(Date()))
            put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
            put(MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/Vixya") // o mesmo álbum dos cortes
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        },
    )!!
    private val aberto = naGaleria?.let { c.contentResolver.openFileDescriptor(it, "rw")!! }
    private val muxer = if (aberto != null) {
        MediaMuxer(aberto.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    } else {
        MediaMuxer(destino!!, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    }
    private val todas = CountDownLatch(faixas)

    /** O instante zero, em microssegundos do relógio do aparelho: vale para a imagem e para o som. */
    val inicio = System.nanoTime() / 1000

    val endereco = naGaleria?.toString() ?: destino!!

    /** Uma faixa a mais; ou uma que não vem, com [formato] nulo. Espera pelas outras e devolve o número dela. */
    fun faixa(formato: MediaFormat?): Int {
        val n = synchronized(this) {
            val n = if (formato == null) -1 else muxer.addTrack(formato)
            if (todas.count == 1L) muxer.start()
            todas.countDown()
            n
        }
        check(todas.await(8, TimeUnit.SECONDS)) { "uma faixa não começou" }
        return n
    }

    fun escrever(faixa: Int, dados: ByteBuffer, info: MediaCodec.BufferInfo) = synchronized(this) {
        muxer.writeSampleData(faixa, dados, info)
    }

    /** Fecha o arquivo e diz se ele presta. O que não presta some. */
    fun fechar(): Boolean {
        val deu = runCatching { muxer.stop() }.isSuccess
        runCatching { muxer.release() }
        aberto?.close()
        if (naGaleria == null) {
            if (!deu) File(destino!!).delete()
        } else if (deu) {
            c.contentResolver.update(naGaleria, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } else {
            c.contentResolver.delete(naGaleria, null, null)
        }
        return deu
    }
}

/** Um codificador já ligado e a faixa dele no [filme]. */
class Faixa(val codec: MediaCodec, private val filme: Filme) {
    private var n = -1
    private val info = MediaCodec.BufferInfo()

    /** Passa para o filme o que está pronto, esperando até [us] microssegundos pelo primeiro. Devolve false quando acabou. */
    fun escoar(us: Long): Boolean {
        var espera = us
        while (true) {
            val i = codec.dequeueOutputBuffer(info, espera)
            espera = 0
            if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                n = filme.faixa(codec.outputFormat)
            } else if (i < 0) {
                return true
            } else {
                // a "configuração" já foi junto com o formato
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    info.presentationTimeUs = (info.presentationTimeUs - filme.inicio).coerceAtLeast(0)
                    filme.escrever(n, codec.getOutputBuffer(i)!!, info)
                }
                val acabou = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                codec.releaseOutputBuffer(i, false)
                if (acabou) return false
            }
        }
    }

    fun soltar() {
        runCatching { codec.stop() }
        codec.release()
    }
}
