package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Workbench.*;

import android.content.*;
import android.net.Uri;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.*;

import java.util.*;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 24, qualifiers = "zh-rCN-w360dp-h780dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.LEGACY)
public class Api24Test {
    @Test
    public void legacyIntentAndOperations() throws Exception {
        Uri a = Uri.parse("content://photos/3.png"), b = Uri.parse("content://photos/1.png");
        ClipData list = ClipData.newRawUri("test", a);
        list.addItem(new ClipData.Item(b));
        Intent share =
                new Intent(Intent.ACTION_SEND_MULTIPLE)
                        .setType("image/*")
                        .putParcelableArrayListExtra(
                                Intent.EXTRA_STREAM, new ArrayList<>(Arrays.asList(a, b)));
        share.setClipData(list);
        assertEquals(List.of(a.toString(), b.toString()), MainActivity.uris(share));
        try (Workbench api = new Workbench(RuntimeEnvironment.getApplication())) {
            api.perform("singleOpen", map(), Steps.QUIET);
            Steps.Plan plan =
                    Steps.Plan.one(
                            false, Steps.Move.transform(PixelEngine.Mode.BLOCK, false, 1, ""));
            api.perform("singleRun", map("plan", encode(plan)), Steps.QUIET);
            api.perform("singleRun", map("plan", encode(plan.inverse())), Steps.QUIET);
            assertEquals(2, api.history.size());
            assertEquals(12, api.perform("selfTest", map(), Steps.QUIET));
        }
    }

    @Test
    public void gcmEnvelopeWithUnicodeOnOldestSdk() throws Exception {
        String data = "小舟 · 兼容 Android 7 🌥️";
        byte[] encrypted = StepEnvelope.seal(data);
        String text = new String(encrypted, "UTF-8");
        assertTrue(text.startsWith("PS2:"));
        assertFalse(text.contains(data));
        assertEquals(data, StepEnvelope.open(text));
        assertEquals("山河.zip", MainActivity.zipTitle("山河.Zip"));
    }

    @Test
    public void oldFileProviderAndOrderedShare() {
        Uri p = Uri.parse("content://library/1"),
                q = Uri.parse("content://library/02"),
                r = Uri.parse("content://library/10");
        Intent send =
                new Intent(Intent.ACTION_SEND_MULTIPLE)
                        .putParcelableArrayListExtra(
                                Intent.EXTRA_STREAM, new ArrayList<>(List.of(r, p, r, q)));
        ClipData permissions = ClipData.newRawUri("grant", p);
        permissions.addItem(new ClipData.Item(q));
        permissions.addItem(new ClipData.Item(r));
        send.setClipData(permissions);
        assertEquals(List.of(r.toString(), p.toString(), q.toString()), MainActivity.uris(send));
        Intent doc = MainActivity.documentIntent("files");
        assertTrue(doc.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false));
        doc.setClipData(permissions);
        doc.setData(r);
        assertEquals(List.of(p.toString(), q.toString(), r.toString()), MainActivity.uris(doc));
    }
}
