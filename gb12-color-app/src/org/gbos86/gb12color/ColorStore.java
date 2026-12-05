package org.gbos86.gb12color;

import android.content.Context;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;

final class ColorStore {
    private static final String FILE_NAME = "color_profile";
    private static final String TMP_NAME = "color_profile.tmp";
    static final int DEFAULT_PROFILE = 3;
    static final int PROFILE_COUNT = 7;

    private static final int[] SHORT_RES = {
        R.string.profile_0_short,
        R.string.profile_1_short,
        R.string.profile_2_short,
        R.string.profile_3_short,
        R.string.profile_4_short,
        R.string.profile_5_short,
        R.string.profile_6_short
    };

    private static final int[] FULL_RES = {
        R.string.profile_0_full,
        R.string.profile_1_full,
        R.string.profile_2_full,
        R.string.profile_3_full,
        R.string.profile_4_full,
        R.string.profile_5_full,
        R.string.profile_6_full
    };

    private ColorStore() {}

    static Context storageContext(Context ctx) {
        try {
            Object de = Context.class
                .getMethod("createDeviceProtectedStorageContext")
                .invoke(ctx);
            if (de instanceof Context) {
                return (Context) de;
            }
        } catch (Throwable ignored) {
        }
        return ctx;
    }

    static int clamp(int profile) {
        return (profile >= 0 && profile < PROFILE_COUNT) ? profile : DEFAULT_PROFILE;
    }

    static int getProfile(Context ctx) {
        File file = new File(storageContext(ctx).getFilesDir(), FILE_NAME);
        if (!file.isFile()) {
            return DEFAULT_PROFILE;
        }
        FileInputStream in = null;
        try {
            in = new FileInputStream(file);
            byte[] buf = new byte[8];
            int n = in.read(buf);
            if (n > 0) {
                String s = new String(buf, 0, n, StandardCharsets.US_ASCII).trim();
                if (s.length() == 1) {
                    char c = s.charAt(0);
                    if (c >= '0' && c <= '6') {
                        return c - '0';
                    }
                }
            }
        } catch (Throwable ignored) {
        } finally {
            if (in != null) {
                try { in.close(); } catch (Throwable ignored) {}
            }
        }
        return DEFAULT_PROFILE;
    }

    static boolean setProfile(Context ctx, int profile) {
        int val = clamp(profile);
        File dir = storageContext(ctx).getFilesDir();
        if (!dir.exists() && !dir.mkdirs()) {
            return false;
        }
        File tmp = new File(dir, TMP_NAME);
        File dst = new File(dir, FILE_NAME);
        FileOutputStream out = null;
        try {
            out = new FileOutputStream(tmp, false);
            out.write((Integer.toString(val) + "\n").getBytes(StandardCharsets.US_ASCII));
            out.getFD().sync();
            out.close();
            out = null;
            if (!tmp.renameTo(dst)) {
                out = new FileOutputStream(dst, false);
                out.write((Integer.toString(val) + "\n").getBytes(StandardCharsets.US_ASCII));
                out.getFD().sync();
            }
            return true;
        } catch (Throwable ignored) {
            return false;
        } finally {
            if (out != null) {
                try { out.close(); } catch (Throwable ignored) {}
            }
            if (tmp.exists()) {
                tmp.delete();
            }
        }
    }

    static int cyclePrimary(int current) {
        if (current < 0 || current >= 3) {
            return 0;
        }
        return current + 1;
    }

    static String getShortLabel(Context ctx, int profile) {
        return ctx.getString(SHORT_RES[clamp(profile)]);
    }

    static String[] getFullLabels(Context ctx) {
        String[] labels = new String[PROFILE_COUNT];
        for (int i = 0; i < PROFILE_COUNT; i++) {
            labels[i] = ctx.getString(FULL_RES[i]);
        }
        return labels;
    }
}
