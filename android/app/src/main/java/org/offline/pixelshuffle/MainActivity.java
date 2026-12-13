package org.offline.pixelshuffle;

import static org.offline.pixelshuffle.Workbench.map;

import android.content.*;
import android.net.Uri;
import android.os.*;
import android.provider.MediaStore;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.Result;

import java.io.*;
import java.util.*;
import java.util.concurrent.*;

/**
 * This activity provides system pickers and the pixel worker. All visible app screens are Flutter.
 */
public final class MainActivity extends FlutterActivity implements MethodChannel.MethodCallHandler {
    static final String NAME = "org.offline.pixelshuffle/studio2";
    static final int PICK = 1901, SAVE = 1902;
    private final ExecutorService serial = Executors.newSingleThreadExecutor();
    private final Handler ui = new Handler(Looper.getMainLooper());
    private Workbench core;
    private MethodChannel channel;
    private Result picker;
    private Map<?, ?> output;
    private final List<Map<String, Object>> beforeReady = new ArrayList<>();
    private volatile boolean disposed;
    private boolean ready;
    private final ConcurrentHashMap<Integer, Job> jobs = new ConcurrentHashMap<>();

    private static final class Job {
        Thread thread;
        boolean stop;

        synchronized void begin() {
            if (stop) throw new CancellationException();
            thread = Thread.currentThread();
        }

        synchronized void cancel() {
            stop = true;
            if (thread != null) thread.interrupt();
        }

        synchronized void finish() {
            thread = null;
            Thread.interrupted();
        }
    }

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        core = new Workbench(this);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), NAME);
        channel.setMethodCallHandler(this);
        Map<String, Object> first = shared(getIntent());
        if (first != null) beforeReady.add(first);
    }

    // Keep one authoritative ordered list per intent. A clip in a share often grants access
    // in a different order than EXTRA_STREAM; a picker may also return its cover separately.
    // Never promote a preview, sort by the URI text, or silently truncate an oversized batch.
    static List<String> uris(Intent data) {
        if (data == null) return Collections.emptyList();
        if (Intent.ACTION_VIEW.equals(data.getAction()) && local(data.getData()))
            return Collections.singletonList(data.getData().toString());
        LinkedHashSet<String> clip = new LinkedHashSet<>(), streams = new LinkedHashSet<>();
        ClipData all = data.getClipData();
        if (all != null) {
            for (int i = 0; i < all.getItemCount() && clip.size() <= Album.MAX; ++i)
                addLocal(clip, all.getItemAt(i).getUri());
        }
        Bundle extras = data.getExtras();
        Object extra = extras == null ? null : extras.get(Intent.EXTRA_STREAM);
        if (extra instanceof Object[] array) extra = Arrays.asList(array);
        if (extra instanceof List<?> list) {
            for (Object v : list) {
                addLocal(streams, v);
                if (streams.size() > Album.MAX) break;
            }
        } else addLocal(streams, extra);
        boolean share =
                Intent.ACTION_SEND_MULTIPLE.equals(data.getAction())
                        || Intent.ACTION_SEND.equals(data.getAction());
        // Prefer the real multi-selection to a single preview in either field. For two
        // multi-item lists use the field specified by that particular Android contract.
        boolean useStreams =
                !streams.isEmpty()
                        && (clip.isEmpty()
                                || (streams.size() > 1 && clip.size() == 1)
                                || (share && (streams.size() > 1 || clip.size() == 1)));
        LinkedHashSet<String> chosen = useStreams ? streams : clip;
        if (chosen.isEmpty()) addLocal(chosen, data.getData());
        return new ArrayList<>(chosen);
    }

    private static boolean local(Uri uri) {
        return uri != null && "content".equals(uri.getScheme());
    }

    private static void addLocal(Set<String> dest, Object value) {
        if (value instanceof Uri uri && local(uri)) dest.add(uri.toString());
    }

    private Map<String, Object> shared(Intent i) {
        if (i == null) return null;
        String act = i.getAction();
        if (!Intent.ACTION_SEND.equals(act)
                && !Intent.ACTION_SEND_MULTIPLE.equals(act)
                && !Intent.ACTION_VIEW.equals(act)) return null;
        try {
            List<String> all = uris(i);
            if (all.isEmpty()) return null;
            boolean zip =
                    Album.isZip(i.getType())
                            || Intent.ACTION_VIEW.equals(act)
                            || Album.isZip(Uri.parse(all.get(0)).getLastPathSegment());
            return map("archive", zip, "uris", all);
        } catch (RuntimeException ignored) {
            return null;
        }
    }

    @Override
    protected void onNewIntent(Intent incoming) {
        super.onNewIntent(incoming);
        Map<String, Object> share = shared(incoming);
        if (share == null) return;
        if (ready && !disposed) channel.invokeMethod("share", share);
        else if (!disposed) beforeReady.add(share);
    }

    @Override
    public void onMethodCall(MethodCall call, Result reply) {
        Map<?, ?> a = call.arguments instanceof Map<?, ?> m ? m : Collections.emptyMap();
        try {
            switch (call.method) {
                case "initial" -> {
                    ready = true;
                    // A second onNewIntent during cold launch must not replace the first import.
                    Map<String, Object> first = beforeReady.isEmpty() ? null : beforeReady.get(0);
                    if (beforeReady.size() > 1)
                        first.put(
                                "following",
                                new ArrayList<>(beforeReady.subList(1, beforeReady.size())));
                    reply.success(first);
                    beforeReady.clear();
                }
                case "pick" -> choose((String) a.get("kind"), reply);
                case "export" -> save(a, reply);
                case "paste" -> {
                    ClipboardManager manager =
                            (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                    ClipData clip = manager == null ? null : manager.getPrimaryClip();
                    Intent i = new Intent();
                    i.setClipData(clip);
                    List<String> src = uris(i);
                    if (src.isEmpty()) reply.error("input", "剪贴板中没有可读取的图片。", null);
                    else reply.success(src);
                }
                case "cancel" -> {
                    Job job = jobs.get(ticket(a));
                    if (job != null) job.cancel();
                    reply.success(true);
                }
                default -> enqueue(call.method, a, null, reply);
            }
        } catch (RuntimeException bad) {
            if (picker == reply) {
                picker = null;
                output = null;
            }
            reply.error("picker", "未能打开系统选择器，请改用文件或从相册分享。", null);
        }
    }

    private void choose(String kind, Result result) {
        if (picker != null) {
            result.error("busy", "请先完成上一次选择。", null);
            return;
        }
        picker = result;
        if ("gallery".equals(kind)) {
            if (Build.VERSION.SDK_INT >= 33) {
                try {
                    startActivityForResult(photoIntent(), PICK);
                    return;
                } catch (RuntimeException ignored) {
                }
            }
            Intent intent =
                    new Intent(Intent.ACTION_GET_CONTENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("image/*")
                            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            startActivityForResult(Intent.createChooser(intent, "从图库选择"), PICK);
            return;
        }
        if ("external".equals(kind)) {
            startActivityForResult(externalIntent(), PICK);
            return;
        }
        startActivityForResult(documentIntent(kind), PICK);
    }

    static Intent externalIntent() {
        Intent request =
                new Intent(Intent.ACTION_GET_CONTENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("image/*")
                        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
        return Intent.createChooser(request, "第三方程序打开");
    }

    @android.annotation.TargetApi(33)
    static Intent photoIntent() {
        Intent photo = new Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*");
        photo.putExtra(
                MediaStore.EXTRA_PICK_IMAGES_MAX,
                Math.min(Album.MAX, MediaStore.getPickImagesMaxLimit()));
        // A string extra, not a method call: upgraded system pickers on older releases
        // can honor it too. Pickers that do not support the option ignore it.
        photo.putExtra(MediaStore.EXTRA_PICK_IMAGES_IN_ORDER, true);
        return photo;
    }

    static Intent documentIntent(String kind) {
        boolean chart = "chart".equals(kind), zip = "zip".equals(kind);
        Intent doc =
                new Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(chart ? "image/png" : zip ? "*/*" : "image/*");
        if (!chart) doc.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
        return doc;
    }

    private void save(Map<?, ?> a, Result result) {
        if (picker != null) {
            result.error("busy", "请先完成上一次选择。", null);
            return;
        }
        Intent out = exportIntent(a);
        picker = result;
        output = a;
        startActivityForResult(out, SAVE);
    }

    // ACTION_CREATE_DOCUMENT receives a filename, never a path. Mirror the Flutter form's
    // validation so a missing or invalid channel value always falls back to a safe title.
    static String zipTitle(Object value) {
        String fallback = "图片合集.zip";
        if (!(value instanceof String text)) return fallback;
        text = PixelEngine.clean(text);
        while (text.toLowerCase(Locale.ROOT).endsWith(".zip"))
            text = PixelEngine.clean(text.substring(0, text.length() - 4));
        if (text.isEmpty()
                || text.startsWith(".")
                || text.endsWith(".")
                || text.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 220)
            return fallback;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (Character.isISOControl(c)
                    || "/\\:*?\"<>|".indexOf(c) >= 0
                    || (c >= 0x202a && c <= 0x202e)
                    || (c >= 0x2066 && c <= 0x2069)) return fallback;
        }
        return text + ".zip";
    }

    static Intent exportIntent(Map<?, ?> a) {
        String kind = (String) a.get("kind");
        boolean jpg = Boolean.TRUE.equals(a.get("jpg"));
        String ext = jpg ? ".jpg" : ".png";
        String type =
                kind.equals("zip")
                        ? "application/zip"
                        : kind.equals("chart") || !jpg ? "image/png" : "image/jpeg";
        String name =
                switch (kind) {
                    case "zip" -> zipTitle(a.get("zipName"));
                    case "chart" -> "step.png";
                    case "page" -> (1 + ((Number) a.get("index")).intValue()) + ext;
                    default -> "处理结果" + ext;
                };
        return new Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType(type)
                .putExtra(Intent.EXTRA_TITLE, name);
    }

    @Override
    protected void onActivityResult(int code, int result, Intent data) {
        super.onActivityResult(code, result, data);
        if ((code != PICK && code != SAVE) || picker == null) return;
        Result reply = picker;
        Map<?, ?> params = output;
        picker = null;
        output = null;
        if (result != RESULT_OK || data == null) {
            reply.success(null);
            return;
        }
        try {
            if (code == PICK) {
                List<String> list = uris(data);
                if (list.isEmpty()) reply.error("pick", "没有获得文件读取权限。", null);
                else reply.success(list);
            } else {
                Uri uri = data.getData();
                if (uri == null || !"content".equals(uri.getScheme()) || params == null)
                    reply.error("save", "无法写入所选位置。", null);
                else enqueue("write", params, uri, reply);
            }
        } catch (RuntimeException ignored) {
            reply.error("input", "系统未提供可用的文件，请重新选择。", null);
        }
    }

    static int ticket(Map<?, ?> a) {
        return a.get("ticket") instanceof Number i ? i.intValue() : 0;
    }

    private void enqueue(String method, Map<?, ?> a, Uri dest, Result result) {
        final int ticket = ticket(a);
        Job job = new Job();
        if (ticket != 0) jobs.put(ticket, job);
        serial.execute(
                () -> {
                    if (disposed) return;
                    Steps.Progress progress =
                            s -> {
                                PixelEngine.active();
                                if (ticket != 0)
                                    ui.post(
                                            () -> {
                                                if (!disposed)
                                                    channel.invokeMethod(
                                                            "progress",
                                                            map("ticket", ticket, "text", s));
                                            });
                            };
                    Object value = null;
                    String error = null;
                    boolean canceled = false;
                    try {
                        job.begin();
                        if (dest != null) {
                            try (OutputStream out =
                                    getContentResolver().openOutputStream(dest, "w")) {
                                if (out == null) throw new IOException();
                                core.write(a, out, progress);
                                value = true;
                            }
                        } else value = core.perform(method, a, progress);
                    } catch (CancellationException cancel) {
                        canceled = true;
                    } catch (Steps.Problem p) {
                        error = p.getMessage();
                    } catch (SecurityException denied) {
                        error = "文件读取授权已失效，请重新选择。";
                    } catch (OutOfMemoryError tooBig) {
                        error = "可用内存不足，请使用较小图片或拆分批次。";
                    } catch (Exception e) {
                        error = dest != null ? "导出未完成，请检查目标位置和可用空间。" : "无法读取图片或文件不完整，请检查后重试。";
                    } finally {
                        job.finish();
                        if (ticket != 0) jobs.remove(ticket, job);
                    }
                    String notice = error;
                    boolean wasCanceled = canceled;
                    Object out = value;
                    ui.post(
                            () -> {
                                if (disposed) return;
                                if (wasCanceled) result.error("canceled", "已取消", null);
                                else if (notice != null) result.error("operation", notice, null);
                                else result.success(out);
                            });
                });
    }

    @Override
    protected void onDestroy() {
        disposed = true;
        if (channel != null) channel.setMethodCallHandler(null);
        for (Job job : jobs.values()) job.cancel();
        jobs.clear();
        beforeReady.clear();
        picker = null;
        output = null;
        serial.execute(
                () -> {
                    if (core != null) core.close();
                });
        serial.shutdown();
        ui.removeCallbacksAndMessages(null);
        super.onDestroy();
    }
}
