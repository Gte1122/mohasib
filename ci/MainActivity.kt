package app.rebuild.mohasib

import android.Manifest
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbManager
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

// local_auth (screen locks) needs a FragmentActivity
class MainActivity : FlutterFragmentActivity() {
    // Bluetooth calls block, so they run one at a time off the main thread
    private val io = Executors.newSingleThreadExecutor()
    private var printer: BluetoothSocket? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "mohasib/screen").setMethodCallHandler { call, result ->
            if (call.method == "keepOn") {
                if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                result.success(null)
            } else if (call.method == "beep") {
                try {
                    val tg = android.media.ToneGenerator(android.media.AudioManager.STREAM_MUSIC, 100)
                    tg.startTone(android.media.ToneGenerator.TONE_PROP_BEEP, 120)
                    android.os.Handler(mainLooper).postDelayed({ tg.release() }, 300)
                } catch (e: Exception) {
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "mohasib/open").setMethodCallHandler { call, result ->
            if (call.method != "view") return@setMethodCallHandler result.notImplemented()
            try {
                val dir = java.io.File(cacheDir, "reports").apply { mkdirs() }
                val file = java.io.File(dir, call.argument<String>("name")!!)
                file.writeBytes(call.argument<ByteArray>("bytes")!!)
                val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.reportfiles", file)
                val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, call.argument<String>("mime")).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                startActivity(Intent.createChooser(view, "فتح التقرير بواسطة").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                result.success(true)
            } catch (e: android.content.ActivityNotFoundException) {
                result.success(false)
            } catch (e: Exception) {
                result.error("open", e.message, null)
            }
        }
        MethodChannel(messenger, "mohasib/notify").setMethodCallHandler { call, result ->
            if (call.method == "schedule") {
                schedule(call.arguments as List<*>)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "mohasib/printer").setMethodCallHandler { call, result ->
            if (call.method == "usbPrint") {
                usbPrint(call.argument<ByteArray>("bytes")!!, result)
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 7)
                result.error("permission", "اسمح بالوصول للأجهزة القريبة ثم أعد المحاولة", null)
                return@setMethodCallHandler
            }
            val adapter = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
            if (adapter == null || !adapter.isEnabled) {
                result.error("off", "قم بتشغيل البلوتوث أولاً", null)
                return@setMethodCallHandler
            }
            io.execute {
                try {
                    val value: Any? = when (call.method) {
                        "devices" -> adapter.bondedDevices.map { mapOf("name" to (it.name ?: it.address), "address" to it.address) }
                        "connect" -> { connect(adapter.getRemoteDevice(call.argument<String>("address"))); null }
                        "print" -> {
                            if (printer?.isConnected != true || printer?.remoteDevice?.address != call.argument<String>("address")) {
                                connect(adapter.getRemoteDevice(call.argument<String>("address")))
                            }
                            try {
                                write(call.argument<ByteArray>("bytes")!!)
                            } catch (e: Exception) {
                                // the printer dropped the old link: connect once more
                                connect(adapter.getRemoteDevice(call.argument<String>("address")))
                                write(call.argument<ByteArray>("bytes")!!)
                            }
                            null
                        }
                        "disconnect" -> { close(); null }
                        else -> null
                    }
                    runOnUiThread { result.success(value) }
                } catch (e: Exception) {
                    close()
                    runOnUiThread { result.error("printer", "تعذر الاتصال بالطابعة", e.message) }
                }
            }
        }
    }

    /** Replaces the waiting expiry warnings with [items] (at, title, body). */
    private fun schedule(items: List<*>) {
        if (items.isNotEmpty() && Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8)
        }
        val alarms = getSystemService(ALARM_SERVICE) as AlarmManager
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        for (i in 0 until 60) {
            val intent = Intent(this, ExpiryReceiver::class.java)
            val item = items.getOrNull(i) as Map<*, *>?
            if (item != null) {
                intent.putExtra("title", item["title"] as String).putExtra("body", item["body"] as String)
            }
            val pending = PendingIntent.getBroadcast(this, 100 + i, intent, flags)
            if (item == null) alarms.cancel(pending)
            else alarms.set(AlarmManager.RTC_WAKEUP, (item["at"] as Number).toLong(), pending)
        }
    }

    /** Writes to the first USB printer; an empty array only checks the printer and its permission. */
    private fun usbPrint(bytes: ByteArray, result: MethodChannel.Result) {
        val usb = getSystemService(USB_SERVICE) as UsbManager
        val found = usb.deviceList.values.firstNotNullOfOrNull { d ->
            (0 until d.interfaceCount).map { d.getInterface(it) }
                .firstOrNull { it.interfaceClass == UsbConstants.USB_CLASS_PRINTER }?.let { d to it }
        }
        if (found == null) {
            result.error("usb", "لم يتم العثور على طابعة USB", null)
            return
        }
        val (device, face) = found
        if (!usb.hasPermission(device)) {
            val flags = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0
            usb.requestPermission(device, PendingIntent.getBroadcast(this, 0, Intent("mohasib.USB"), flags))
            result.error("permission", "اسمح بالوصول للطابعة ثم أعد المحاولة", null)
            return
        }
        io.execute {
            try {
                val out = (0 until face.endpointCount).map { face.getEndpoint(it) }
                    .first { it.direction == UsbConstants.USB_DIR_OUT }
                val link = usb.openDevice(device)!!
                try {
                    check(link.claimInterface(face, true))
                    var sent = 0
                    while (sent < bytes.size) {
                        val n = link.bulkTransfer(out, bytes, sent, minOf(16384, bytes.size - sent), 10000)
                        check(n > 0)
                        sent += n
                    }
                } finally {
                    link.close()
                }
                runOnUiThread { result.success(null) }
            } catch (e: Exception) {
                runOnUiThread { result.error("usb", "تعذرت الطباعة عبر USB", e.message) }
            }
        }
    }

    private fun connect(device: android.bluetooth.BluetoothDevice) {
        close()
        // the standard serial port service used by receipt printers
        val socket = device.createRfcommSocketToServiceRecord(UUID.fromString("00001101-0000-1000-8000-00805F9B34FB"))
        socket.connect()
        printer = socket
    }

    private fun write(bytes: ByteArray) {
        val out = printer!!.outputStream
        out.write(bytes)
        out.flush()
    }

    private fun close() {
        try { printer?.close() } catch (_: Exception) {}
        printer = null
    }
}

class ExpiryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel("expiry", "انتهاء الأصناف", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(context, "expiry")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val flags = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0
        val body = intent.getStringExtra("body")
        builder.setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(intent.getStringExtra("title"))
            .setContentText(body)
            .setContentIntent(PendingIntent.getActivity(context, 0, open, flags))
            .setAutoCancel(true)
        manager.notify(body.hashCode(), builder.build())
    }
}
