package com.vinyapps.vixya_app

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import java.nio.ByteOrder

/**
 * O som de uma gravação: o que o aparelho toca (vídeo, música, jogo) somado ao microfone. Do Android 10 em diante.
 *
 * Chamada é diferente: o Android não entrega a voz dela a app nenhum e ainda cala o microfone dos outros. Só ouve quem
 * a pessoa ligou em Acessibilidade ([Chamadas]), e pela entrada "reconhecimento de voz". A voz do outro lado chega pelo
 * viva-voz. [calado] conta que faltou isso.
 */
@SuppressLint("MissingPermission", "NewApi") // quem chama já pediu o microfone e conferiu a versão
class Som(c: Context, tela: MediaProjection, private val filme: Filme, private val acabou: () -> Boolean) {
    private val audio = c.getSystemService(AudioManager::class.java)
    private var emChamada = false
    private var mic = microfone()
    private val aparelho = AudioRecord.Builder()
        .setAudioFormat(formato(AudioFormat.CHANNEL_IN_STEREO)).setBufferSizeInBytes(FOLGA * 2)
        .setAudioPlaybackCaptureConfig(
            AudioPlaybackCaptureConfiguration.Builder(tela).addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME).addMatchingUsage(AudioAttributes.USAGE_UNKNOWN).build(),
        ).build()
    private val faixa = Faixa(
        MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
            val f = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, TAXA, 2)
            f.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            f.setInteger(MediaFormat.KEY_BIT_RATE, 160_000)
            f.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, BLOCO * 4)
            configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            start()
        },
        filme,
    )

    @Volatile var calado = false
        private set

    private var comeco = 0L // microssegundos do relógio do aparelho
    private var blocos = 0L // já escritos

    private fun formato(canais: Int) =
        AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(TAXA).setChannelMask(canais).build()

    private fun microfone() = AudioRecord.Builder()
        .setAudioSource(if (emChamada) MediaRecorder.AudioSource.VOICE_RECOGNITION else MediaRecorder.AudioSource.MIC)
        .setAudioFormat(formato(AudioFormat.CHANNEL_IN_MONO)).setBufferSizeInBytes(FOLGA).build()

    /** Grava até [acabou]. Roda numa linha só dela. */
    fun gravar() {
        try {
            aparelho.startRecording()
            mic.startRecording()
            comeco = System.nanoTime() / 1000
            val pcm = ShortArray(BLOCO * 2)
            val voz = ShortArray(BLOCO)
            var atrasados = 0
            while (!acabou()) {
                if (blocos % 24 == 0L) conferirChamada() // a cada meio segundo
                ler(aparelho, pcm)
                ler(mic, voz)
                val ganho = if (emChamada) 3 else 1 // esta entrada vem crua, sem o reforço que o Android dá à voz
                for (i in pcm.indices) pcm[i] = (pcm[i] + voz[i / 2] * ganho).coerceIn(-32768, 32767).toShort()
                escrever(pcm)
                // o que só esperava na fila é lido num instante; atraso que dura um segundo é som que se perdeu
                atrasados = if (atraso() > 200_000) atrasados + 1 else 0
                if (atrasados > 48) {
                    acertar()
                    atrasados = 0
                }
            }
            escrever(ShortArray(BLOCO * 2), fim = true)
            var voltas = 0
            while (faixa.escoar(100_000) && voltas++ < 20) Unit
        } finally {
            aparelho.release()
            mic.release()
            faixa.soltar()
        }
    }

    /** Começou ou acabou uma chamada: o microfone muda de entrada. */
    private fun conferirChamada() {
        val agora = audio.mode == AudioManager.MODE_IN_CALL || audio.mode == AudioManager.MODE_IN_COMMUNICATION
        if (agora != emChamada) {
            Log.w("Vixya", "chamada na gravação: $agora (modo ${audio.mode})")
            emChamada = agora
            mic.release()
            mic = microfone()
            mic.startRecording()
            acertar()
        } else if (agora && !calado && mic.activeRecordingConfiguration?.isClientSilenced == true) {
            Log.w("Vixya", "o Android calou o microfone na chamada")
            calado = true
        }
    }

    /** Um bloco inteiro; em silêncio, e no tempo certo, se a fonte falhou. */
    private fun ler(de: AudioRecord, b: ShortArray) {
        var n = 0
        while (n < b.size) {
            val k = de.read(b, n, b.size - n)
            if (k <= 0) {
                b.fill(0, n)
                Thread.sleep(BLOCO * 1000L / TAXA)
                return
            }
            n += k
        }
    }

    /** Quanto o som escrito está atrás do relógio, em microssegundos. */
    private fun atraso() = System.nanoTime() / 1000 - comeco - blocos * BLOCO * 1_000_000 / TAXA

    /** Joga fora o que ficou para trás e completa com silêncio: senão, dali em diante, a voz sairia antes da imagem. */
    private fun acertar() {
        val sobra = ShortArray(BLOCO)
        for (r in listOf(aparelho, mic)) while (r.read(sobra, 0, BLOCO, AudioRecord.READ_NON_BLOCKING) == BLOCO) Unit
        val silencio = ShortArray(BLOCO * 2)
        while (atraso() > 40_000) escrever(silencio)
    }

    private fun escrever(pcm: ShortArray, fim: Boolean = false) {
        val us = comeco + blocos++ * BLOCO * 1_000_000 / TAXA
        val i = faixa.codec.dequeueInputBuffer(200_000)
        if (i >= 0) { // senão o codificador engasgou, e falta um pedacinho
            faixa.codec.getInputBuffer(i)!!.order(ByteOrder.nativeOrder()).asShortBuffer().put(pcm)
            faixa.codec.queueInputBuffer(i, 0, pcm.size * 2, us, if (fim) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
        }
        if (!fim) faixa.escoar(0)
    }

    private companion object {
        const val TAXA = 48000
        const val BLOCO = 1024 // um quadro de AAC: 21 milésimos
        const val FOLGA = 48000 // meio segundo de microfone, em bytes
    }
}

/** Não faz nada e não lê nada: existir ligada é a condição do Android para o Vixya ouvir durante uma chamada. */
class Chamadas : AccessibilityService() {
    override fun onAccessibilityEvent(e: AccessibilityEvent?) = Unit
    override fun onInterrupt() = Unit
}
