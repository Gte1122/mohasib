package app.rebuild.mohasib

import android.Manifest
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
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
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "mohasib/printer").setMethodCallHandler { call, result ->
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
