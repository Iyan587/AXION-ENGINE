package com.destian.axionengine.php;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.IBinder;

/** Menjaga proses PHP tetap hidup saat browser dibuka. */
public class KeepAliveService extends Service {
    @Override
    public IBinder onBind(Intent intent) { return null; }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager.class).createNotificationChannel(
                    new NotificationChannel("php", "PHP Server", NotificationManager.IMPORTANCE_LOW));
            b = new Notification.Builder(this, "php");
        } else {
            b = new Notification.Builder(this);
        }
        Notification n = b.setContentTitle("AXION Engine")
                .setContentText("Server PHP aktif")
                .setSmallIcon(android.R.drawable.stat_notify_sync)
                .build();
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        } else {
            startForeground(1, n);
        }
        return START_NOT_STICKY;
    }
}
