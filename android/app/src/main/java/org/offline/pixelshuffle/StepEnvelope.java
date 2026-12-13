package org.offline.pixelshuffle;

import static org.offline.pixelshuffle.Steps.Problem;

import android.util.Base64;

import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/**
 * Versioned, portable envelope for the entire machine-readable recipe. Image seeds are data, never
 * key material. This is a shared file-format key, NOT a user secret or a signing key: the app must
 * be able to read the same file offline on a second device without a prompt. It prevents casual
 * plaintext inspection, not extraction by someone with this implementation.
 */
final class StepEnvelope {
    private StepEnvelope() {}

    static final String PREFIX = "PS2:";
    private static final String FORMAT_KEY = "e9sIlgAO9nWpX5r4OuunX03DuiXWeB9tMNwDurnrINw=";
    private static final byte[] CONTEXT =
            ("PixelShuffleSteps\0\0\0\0\0" + PREFIX).getBytes(StandardCharsets.US_ASCII);
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final int IV = 12, MAC = 16;
    static final int LIMIT = PREFIX.length() + 4 * ((IV + RecipePng.MAX_JSON + MAC + 2) / 3);
    private static final String BAD = "步骤数据校验失败。请使用原始、完整的步骤 PNG。";

    private static Cipher cipher(int mode, byte[] nonce) throws GeneralSecurityException {
        Cipher engine = Cipher.getInstance("AES/GCM/NoPadding");
        SecretKeySpec key = new SecretKeySpec(Base64.decode(FORMAT_KEY, Base64.NO_WRAP), "AES");
        engine.init(mode, key, new GCMParameterSpec(MAC * 8, nonce));
        engine.updateAAD(CONTEXT);
        return engine;
    }

    /** Standard PNG iTXt is UTF-8 text. Only encode the sealed bytes as Base64. */
    static byte[] seal(String json) throws Problem {
        byte[] raw = json.getBytes(StandardCharsets.UTF_8);
        try {
            if (raw.length < 1 || raw.length > RecipePng.MAX_JSON) throw new Problem("步骤数据过长。");
            byte[] nonce = new byte[IV];
            RANDOM.nextBytes(nonce);
            byte[] encrypted = cipher(Cipher.ENCRYPT_MODE, nonce).doFinal(raw);
            byte[] packet =
                    ByteBuffer.allocate(IV + encrypted.length).put(nonce).put(encrypted).array();
            return (PREFIX + Base64.encodeToString(packet, Base64.NO_WRAP))
                    .getBytes(StandardCharsets.US_ASCII);
        } catch (GeneralSecurityException e) {
            // Do not silently export a plaintext fallback, even on a broken crypto provider.
            throw new Problem("无法加密步骤数据，未生成步骤图。");
        } finally {
            Arrays.fill(raw, (byte) 0);
        }
    }

    /** Only legacy objects may enter the old decoder directly. Never retry a failed PS2 as JSON. */
    static String open(String text) throws Problem {
        if (!text.startsWith(PREFIX)) {
            if (text.trim().startsWith("{")
                    && text.getBytes(StandardCharsets.UTF_8).length <= RecipePng.MAX_JSON)
                return text;
            throw new Problem("步骤图版本不支持或已损坏。");
        }
        if (text.length() > LIMIT) throw new Problem(BAD);
        byte[] raw = null;
        try {
            String body = text.substring(PREFIX.length());
            byte[] packet = Base64.decode(body, Base64.NO_WRAP);
            if (packet.length <= IV + MAC
                    || packet.length > IV + RecipePng.MAX_JSON + MAC
                    || !Base64.encodeToString(packet, Base64.NO_WRAP).equals(body))
                throw new Problem(BAD);
            raw =
                    cipher(Cipher.DECRYPT_MODE, Arrays.copyOf(packet, IV))
                            .doFinal(packet, IV, packet.length - IV);
            return StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(raw)).toString();
        } catch (GeneralSecurityException | IllegalArgumentException | CharacterCodingException e) {
            throw new Problem(BAD);
        } finally {
            if (raw != null) Arrays.fill(raw, (byte) 0);
        }
    }
}
