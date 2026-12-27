package com.destian.axionengine.php;

import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.util.Log;

import org.godotengine.godot.Dictionary;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class AXIONPhpRuntime extends GodotPlugin {
    private static final String TAG = "AXIONPhp";
    private Process server;

    public AXIONPhpRuntime(Godot godot) { super(godot); }

    @Override
    public String getPluginName() { return "AXIONPhpRuntime"; }

    private Context context() { return getActivity().getApplicationContext(); }

    private ProcessBuilder php(String... args) {
        Context c = context();
        String tmp = c.getCacheDir().getAbsolutePath();
        List<String> cmd = new ArrayList<>();
        cmd.add(c.getApplicationInfo().nativeLibraryDir + "/libphp.so");
        cmd.add("-n");
        for (String ini : new String[]{"session.save_path=" + tmp, "upload_tmp_dir=" + tmp,
                "sys_temp_dir=" + tmp, "date.timezone=Asia/Jakarta", "display_errors=1"}) {
            cmd.add("-d");
            cmd.add(ini);
        }
        Collections.addAll(cmd, args);
        ProcessBuilder pb = new ProcessBuilder(cmd).redirectErrorStream(true);
        pb.environment().put("TMPDIR", tmp);
        return pb;
    }

    private static boolean isOpen(int port) {
        try (Socket s = new Socket()) {
            s.connect(new InetSocketAddress("127.0.0.1", port), 200);
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    private static boolean isAlive(Process p) {
        try {
            p.exitValue();
            return false;
        } catch (IllegalThreadStateException e) {
            return true;
        }
    }

    @UsedByGodot
    public synchronized boolean startServer(String documentRoot, String host, int port) {
        stopServer();
        if (isOpen(port)) {
            Log.e(TAG, "Port " + port + " sudah dipakai");
            return false;
        }
        try {
            server = php("-S", host + ":" + port, "-t", documentRoot).start();
            final InputStream out = server.getInputStream();
            new Thread(() -> {
                byte[] buf = new byte[4096];
                try {
                    int n;
                    while ((n = out.read(buf)) > 0) Log.i(TAG, new String(buf, 0, n));
                } catch (IOException ignored) {
                }
            }).start();
            for (int i = 0; i < 30 && isAlive(server); i++) {
                Thread.sleep(100);
                if (isOpen(port) && isAlive(server)) {
                    keepAlive(true);
                    return true;
                }
            }
        } catch (IOException e) {
            Log.e(TAG, "Gagal menjalankan PHP", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        stopServer();
        return false;
    }

    @UsedByGodot
    public synchronized void stopServer() {
        if (server != null) {
            server.destroy();
            try {
                server.waitFor();
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            server = null;
        }
        keepAlive(false);
    }

    private void keepAlive(boolean on) {
        try {
            Context c = context();
            Intent i = new Intent(c, KeepAliveService.class);
            if (!on) c.stopService(i);
            else if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i);
            else c.startService(i);
        } catch (RuntimeException e) {
            Log.w(TAG, "Service latar tidak bisa diubah", e);
        }
    }

    // ---------- htdocs di Android/data/<paket>/htdocs ----------
    // Letaknya di luar files/, jadi FileAccess Godot tidak bisa dipakai (Android 11+).

    /** Menyiapkan folder htdocs publik; "" bila tidak bisa ditulisi. */
    @UsedByGodot
    public String prepareHtdocs() {
        File files = context().getExternalFilesDir(null);
        if (files == null) return "";
        File dir = new File(files.getParentFile(), "htdocs");
        if (!dir.isDirectory() && !dir.mkdirs()) return "";
        try {
            File uji = File.createTempFile(".axion", ".tmp", dir);
            uji.delete();
        } catch (IOException e) {
            Log.e(TAG, "htdocs tidak bisa ditulisi", e);
            return "";
        }
        migrate(dir);
        return dir.getAbsolutePath();
    }

    /** Sekali saja: salin file htdocs lama (penyimpanan internal) tanpa menimpa. */
    private void migrate(File dir) {
        File tanda = new File(context().getFilesDir(), ".htdocs_dipindah");
        File lama = new File(context().getFilesDir(), "htdocs");
        if (tanda.exists()) return;
        try {
            if (lama.isDirectory()) copyMissing(lama, dir);
            tanda.createNewFile();
        } catch (IOException e) {
            Log.e(TAG, "Gagal memindahkan htdocs lama", e);
        }
    }

    private static void copyMissing(File from, File to) throws IOException {
        if (from.isDirectory()) {
            if (!to.isDirectory() && !to.mkdirs()) throw new IOException("mkdir " + to);
            File[] isi = from.listFiles();
            if (isi != null) for (File f : isi) copyMissing(f, new File(to, f.getName()));
        } else if (!to.exists()) {
            try (FileOutputStream out = new FileOutputStream(to)) {
                out.write(readAll(from));
            }
        }
    }

    private static byte[] readAll(File f) throws IOException {
        try (InputStream in = new FileInputStream(f)) {
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) bytes.write(buf, 0, n);
            return bytes.toByteArray();
        }
    }

    /** Semua file (termasuk di subfolder) sebagai path relatif. */
    @UsedByGodot
    public String[] listFiles(String root) {
        List<String> hasil = new ArrayList<>();
        collect(new File(root), "", 0, hasil);
        Collections.sort(hasil);
        return hasil.toArray(new String[0]);
    }

    private static void collect(File dir, String prefix, int depth, List<String> hasil) {
        File[] isi = dir.listFiles();
        if (isi == null) return;
        for (File f : isi) {
            if (hasil.size() >= 500) return;
            if (f.getName().startsWith(".")) continue;
            if (!f.isDirectory()) hasil.add(prefix + f.getName());
            else if (depth < 6) collect(f, prefix + f.getName() + "/", depth + 1, hasil);
        }
    }

    @UsedByGodot
    public boolean fileExists(String path) { return new File(path).isFile(); }

    /** false untuk gambar/file biner atau lebih dari 1 MB: tidak dibuka di editor. */
    @UsedByGodot
    public boolean isTextFile(String path) {
        File f = new File(path);
        if (f.length() > 1024 * 1024) return false;
        try {
            for (byte b : readAll(f)) if (b == 0) return false;
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    @UsedByGodot
    public String readText(String path) {
        try {
            return new String(readAll(new File(path)), "UTF-8");
        } catch (IOException e) {
            Log.e(TAG, "Gagal membaca " + path, e);
            return "";
        }
    }

    @UsedByGodot
    public boolean writeText(String path, String content) {
        File f = new File(path);
        File induk = f.getParentFile();
        if (induk != null && !induk.isDirectory() && !induk.mkdirs()) return false;
        try (FileOutputStream out = new FileOutputStream(f)) {
            out.write(content.getBytes("UTF-8"));
            return true;
        } catch (IOException e) {
            Log.e(TAG, "Gagal menulis " + path, e);
            return false;
        }
    }

    @UsedByGodot
    public Dictionary lintFile(String filePath) {
        Dictionary d = new Dictionary();
        boolean ok = false;
        String message;
        int line = 0;
        try {
            Process p = php("-l", filePath).start();
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = p.getInputStream().read(buf)) > 0) bytes.write(buf, 0, n);
            ok = p.waitFor() == 0;
            message = bytes.toString("UTF-8").trim();
            Matcher m = Pattern.compile("on line (\\d+)").matcher(message);
            if (!ok && m.find()) line = Integer.parseInt(m.group(1));
        } catch (IOException e) {
            message = e.toString();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            message = e.toString();
        }
        d.put("success", ok);
        d.put("message", message);
        d.put("line", line);
        d.put("column", 0);
        d.put("code", ok ? "PHP_OK" : "PHP_PARSE_ERROR");
        return d;
    }
}
