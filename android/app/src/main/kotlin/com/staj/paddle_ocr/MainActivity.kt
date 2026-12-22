package com.staj.paddle_ocr

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

/// lib/telefon.dart'ın Android tarafı: ekranı açık tutma ve son kullanma tarihi bildirimleri.
/// iPhone'daki Siri ile açma Android'de yok ("acilis" her zaman boş döner).
class MainActivity : FlutterActivity() {
    private var izinSonucu: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "urun_okuyucu/telefon")
            .setMethodCallHandler { cagri, sonuc ->
                when (cagri.method) {
                    "acilis" -> sonuc.success(null)
                    "ekranAcik" -> { // kamera açıkken ekran kendiliğinden kilitlenmesin
                        if (cagri.arguments as? Boolean == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        sonuc.success(null)
                    }
                    "izin" -> izinIste(sonuc)
                    "bildirimler" -> {
                        @Suppress("UNCHECKED_CAST")
                        kur(cagri.arguments as? List<Map<String, Any>> ?: emptyList())
                        sonuc.success(null)
                    }
                    else -> sonuc.notImplemented()
                }
            }
    }

    /// Android 13 ve sonrasında bildirim izni sorulur; öncesinde izin kurulumla gelir.
    private fun izinIste(sonuc: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            sonuc.success(true)
            return
        }
        izinSonucu = sonuc
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), IZIN_KODU)
    }

    override fun onRequestPermissionsResult(kod: Int, izinler: Array<out String>, sonuclar: IntArray) {
        super.onRequestPermissionsResult(kod, izinler, sonuclar)
        if (kod != IZIN_KODU) return
        izinSonucu?.success(sonuclar.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        izinSonucu = null
    }

    /// Eski bildirimleri kaldırıp listedekileri o gün saat 10'a kurar.
    /// Not: telefon yeniden başlarsa Android kurulu alarmları siler; uygulama açılınca yeniden kurulur.
    private fun kur(liste: List<Map<String, Any>>) {
        val alarm = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val onceki = getSharedPreferences("bildirim", Context.MODE_PRIVATE)
        for (i in 0 until onceki.getInt("sayi", 0)) {
            alarm.cancel(niyet(i, null))
        }
        var n = 0
        for (b in liste) {
            val metin = b["metin"] as? String ?: continue
            val yil = (b["yil"] as? Number)?.toInt() ?: continue
            val ay = (b["ay"] as? Number)?.toInt() ?: continue
            val gun = (b["gun"] as? Number)?.toInt() ?: continue
            val zaman = Calendar.getInstance().apply {
                clear()
                set(yil, ay - 1, gun, 10, 0)
            }.timeInMillis
            if (zaman < System.currentTimeMillis()) continue
            // Tam saat izni gerektirmeyen yaklaşık alarm: birkaç dakika gecikebilir.
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, zaman, niyet(n, metin))
            n++
        }
        onceki.edit().putInt("sayi", n).apply()
    }

    private fun niyet(no: Int, metin: String?): PendingIntent {
        val i = Intent(this, BildirimAlici::class.java)
        if (metin != null) i.putExtra("metin", metin)
        return PendingIntent.getBroadcast(
            this, no, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    companion object {
        private const val IZIN_KODU = 4711
    }
}

/// Saati gelen son kullanma tarihi bildirimini gösterir.
class BildirimAlici : BroadcastReceiver() {
    override fun onReceive(baglam: Context, niyet: Intent) {
        val metin = niyet.getStringExtra("metin") ?: return
        val yonetici = baglam.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val kanal = "skt"
        if (Build.VERSION.SDK_INT >= 26) {
            yonetici.createNotificationChannel(
                NotificationChannel(kanal, "Son kullanma tarihi", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val ac = PendingIntent.getActivity(
            baglam, 0, Intent(baglam, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE
        )
        val b = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(baglam, kanal)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(baglam)
        }
        val bildirim = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Son kullanma tarihi")
            .setContentText(metin)
            .setStyle(Notification.BigTextStyle().bigText(metin))
            .setContentIntent(ac)
            .setAutoCancel(true)
            .build()
        yonetici.notify(metin.hashCode(), bildirim)
    }
}
