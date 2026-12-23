package com.vinyapps.vixya_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread

/** Os avisos do Vixya: um canal discreto, para o que está andando, e um que toca, para o que ficou pronto. */
object Avisos {
    const val ANDAMENTO = "andamento"
    const val PRONTO = "pronto"
    const val ID_GRAVADOR = 71
    const val ID_VIGIA = 72

    /** Os nomes dos canais aparecem nas configurações do Android; vêm do app, na língua da pessoa. */
    fun canais(c: Context, andamento: String, pronto: String) {
        if (Build.VERSION.SDK_INT < 26) return
        c.getSystemService(NotificationManager::class.java).createNotificationChannels(
            listOf(
                NotificationChannel(ANDAMENTO, andamento, NotificationManager.IMPORTANCE_LOW),
                NotificationChannel(PRONTO, pronto, NotificationManager.IMPORTANCE_HIGH),
            ),
        )
    }

    fun montar(c: Context, canal: String, titulo: String, texto: String, aoTocar: PendingIntent): Notification.Builder {
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, canal) else @Suppress("DEPRECATION") Notification.Builder(c)
        return b.setSmallIcon(R.drawable.ic_aviso).setColor(0xFF17382F.toInt()).setContentTitle(titulo).setContentText(texto)
            .setContentIntent(aoTocar).setOnlyAlertOnce(canal == ANDAMENTO)
    }
}

/**
 * Avisa quando um vídeo fica pronto. O servidor não tem como chamar o celular; então, só enquanto há vídeo sendo feito
 * (uns minutos), um aviso fixo pergunta por ele a cada 5 segundos. Funciona com o app fechado e a tela apagada.
 */
class Vigia : Service() {
    /** [espera]: o "estado/versão" de quando a pessoa levou o pedido ao Claude; enquanto for esse, ele ainda não respondeu. */
    private class Pedido(
        val url: String, val token: String, val espera: String, val textos: Map<String, String>, val desde: Long,
    )

    private var trabalho: Thread? = null
    @Volatile private var ultimo = 0 // o pedido mais novo: parar por um antigo não derruba o que acabou de chegar

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, startId: Int): Int {
        ultimo = startId
        val id = i?.getStringExtra("id")
        if (id == null) {
            if (pedidos.isEmpty()) stopSelf()
            return START_NOT_STICKY
        }
        val textos = i.getBundleExtra("textos")!!.let { b -> b.keySet().associateWith { b.getString(it) ?: "" } }
        val novo = Pedido(i.getStringExtra("url")!!, i.getStringExtra("token")!!, i.getStringExtra("espera")!!, textos,
            System.currentTimeMillis())
        val aviso = andando(id, novo, 0, esperando = novo.espera.isNotEmpty())
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(Avisos.ID_VIGIA, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(Avisos.ID_VIGIA, aviso)
        }
        synchronized(pedidos) {
            pedidos.putIfAbsent(id, novo)
            if (trabalho == null) {
                trabalho = thread {
                    // com a tela apagada o celular dorme, e a pergunta só sairia quando ele acordasse
                    val acordado = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "vixya:vigia")
                    acordado.acquire(LIMITE)
                    vigiar()
                    if (acordado.isHeld) acordado.release()
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun vigiar() {
        while (true) {
            for ((id, p) in pedidos) {
                if (System.currentTimeMillis() - p.desde > LIMITE) {
                    pedidos.remove(id)
                    continue
                }
                val s = runCatching { perguntar(id, p) }.getOrNull() ?: continue // sem rede agora: na próxima volta
                val estado = s.optString("state")
                val esperando = "$estado/${s.optInt("version")}" == p.espera
                if (esperando || estado in FAZENDO) {
                    avisos().notify(Avisos.ID_VIGIA, andando(id, p, if (estado == "RENDERING") s.optInt("progress") else 0, esperando))
                } else {
                    pedidos.remove(id)
                    // a prévia que volta com um motivo é a de antes: a mudança pedida não deu certo
                    val mudancaFalhou = estado == "WAITING_APPROVAL" && !s.isNull("error")
                    if (id != olhando) contar(id, p, if (mudancaFalhou) "MUDANCA" else estado)
                }
            }
            synchronized(pedidos) {
                if (pedidos.isEmpty()) {
                    trabalho = null
                    @Suppress("DEPRECATION")
                    stopForeground(true)
                    stopSelf(ultimo)
                    return
                }
            }
            Thread.sleep(PAUSA)
        }
    }

    private fun perguntar(id: String, p: Pedido): JSONObject {
        val c = URL("${p.url}/jobs/$id").openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 15000
            c.readTimeout = 15000
            c.setRequestProperty("X-Vixya-Token", p.token)
            if (c.responseCode == 404) return JSONObject() // apagado: nada mais a esperar
            return JSONObject(c.inputStream.bufferedReader().readText())
        } finally {
            c.disconnect()
        }
    }

    private fun avisos() = getSystemService(NotificationManager::class.java)

    private fun abrir(id: String) = PendingIntent.getActivity(
        this, id.hashCode(), Intent(this, MainActivity::class.java).putExtra("video", id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun andando(id: String, p: Pedido, feito: Int, esperando: Boolean) =
        Avisos.montar(this, Avisos.ANDAMENTO, p.textos["nome"]!!, p.textos[if (esperando) "esperando" else "andando"]!!, abrir(id))
            .setOngoing(true).setProgress(100, feito, feito == 0).setCategory(Notification.CATEGORY_PROGRESS).build()

    private fun contar(id: String, p: Pedido, estado: String) {
        val texto = p.textos[estado] ?: return // cancelado: nada a dizer
        avisos().notify(id.hashCode(), Avisos.montar(this, Avisos.PRONTO, p.textos["nome"]!!, texto, abrir(id)).setAutoCancel(true).build())
    }

    companion object {
        private val FAZENDO = setOf("QUEUED", "ANALYZING", "PLANNING", "RENDERING")
        private const val PAUSA = 5000L
        private const val LIMITE = 40 * 60 * 1000L

        private val pedidos = ConcurrentHashMap<String, Pedido>()

        fun vigia(id: String) = pedidos.containsKey(id)

        /** O vídeo aberto na tela agora: a própria tela mostra que ficou pronto. */
        @Volatile var olhando = ""
    }
}
