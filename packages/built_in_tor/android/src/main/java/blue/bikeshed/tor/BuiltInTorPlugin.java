package blue.bikeshed.tor;

import android.content.Context;
import android.system.ErrnoException;
import android.system.Os;

import androidx.annotation.NonNull;

import java.io.File;
import java.io.FileOutputStream;
import java.io.FileWriter;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.Writer;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public final class BuiltInTorPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    // One tor for the whole process, whichever engine asks first: tor opens
    // its listeners before locking its data directory, so a second one would
    // take the first one's socket before failing.
    private static Process tor;

    private MethodChannel channel;
    private Context context;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "blue.bikeshed.tor");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "start":
                try {
                    result.success(start(context));
                } catch (IOException | ErrnoException e) {
                    result.error("start", e.getMessage(), null);
                }
                break;
            case "directory":
                result.success(directory(context).getPath());
                break;
            case "running":
                result.success(running());
                break;
            case "stop":
                stop();
                result.success(null);
                break;
            case "forgetClientKeys":
                forgetClientKeys(context);
                result.success(null);
                break;
            default:
                result.notImplemented();
        }
    }

    private static synchronized String start(Context context) throws IOException, ErrnoException {
        File dir = directory(context);
        if (running()) return dir.getPath();

        File keys = clientKeys(context);
        if (!keys.isDirectory() && !keys.mkdirs()) throw new IOException("Cannot create " + keys);
        // tor refuses a socket or key in a directory anyone else can open.
        Os.chmod(dir.getPath(), 0700);
        Os.chmod(keys.getPath(), 0700);
        File torrc = new File(dir, "torrc");
        try (Writer out = new FileWriter(torrc)) {
            out.write("DataDirectory " + dir + "\n"
                    + "SocksPort unix:" + new File(dir, "socks") + " ExtendedErrors\n"
                    + "ControlSocket " + new File(dir, "control") + "\n"
                    + "CookieAuthentication 1\n"
                    + "ClientOnionAuthDir " + keys + "\n"
                    + "__OwningControllerProcess " + android.os.Process.myPid() + "\n"
                    + "AvoidDiskWrites 1\n"
                    + "DormantClientTimeout 10 minutes\n");
        }
        // Its reappearing is what tells the app this tor has written its own.
        new File(dir, "control_auth_cookie").delete();
        File binary = new File(context.getApplicationInfo().nativeLibraryDir, "libtor.so");
        tor = new ProcessBuilder(binary.getPath(), "-f", torrc.getPath())
                .redirectErrorStream(true)
                .start();
        tor.getOutputStream().close();
        copyInBackground(tor.getInputStream(), new File(dir, "log"));
        return dir.getPath();
    }

    private static File directory(Context context) {
        return new File(context.getFilesDir(), "tor");
    }

    private static File clientKeys(Context context) {
        return new File(directory(context), "onion_auth");
    }

    private static synchronized boolean running() {
        if (tor == null) return false;
        try {
            tor.exitValue();
            return false;
        } catch (IllegalThreadStateException e) {
            return true;
        }
    }

    private static synchronized void stop() {
        if (tor != null) tor.destroy();
        tor = null;
    }

    private static synchronized void forgetClientKeys(Context context) {
        stop();
        File[] files = clientKeys(context).listFiles();
        if (files == null) return;
        for (File file : files) file.delete();
    }

    // ProcessBuilder.redirectOutput(File) needs API 26.
    private static void copyInBackground(InputStream in, File log) {
        new Thread(() -> {
            byte[] buffer = new byte[4096];
            try (InputStream input = in; OutputStream out = new FileOutputStream(log)) {
                for (int n; (n = input.read(buffer)) != -1; ) {
                    out.write(buffer, 0, n);
                    out.flush();
                }
            } catch (IOException ignored) {
                // The pipe closes when tor exits.
            }
        }, "tor-log").start();
    }
}
