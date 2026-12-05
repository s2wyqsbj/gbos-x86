package org.gbos86.gb12color;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ComponentName;
import android.content.DialogInterface;
import android.os.Bundle;
import android.service.quicksettings.TileService;
import android.widget.Toast;

public final class MainActivity extends Activity {
    private AlertDialog dialog;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        final int current = ColorStore.getProfile(this);
        final String[] labels = ColorStore.getFullLabels(this);

        dialog = new AlertDialog.Builder(this)
            .setTitle(R.string.dialog_title)
            .setSingleChoiceItems(labels, current, new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface d, int which) {
                    ColorStore.setProfile(MainActivity.this, which);
                    try {
                        TileService.requestListeningState(
                            MainActivity.this,
                            new ComponentName(MainActivity.this, ColorTileService.class)
                        );
                    } catch (Throwable ignored) {
                    }
                    String shortName = ColorStore.getShortLabel(MainActivity.this, which);
                    Toast.makeText(
                        MainActivity.this,
                        getString(R.string.toast_switched, shortName),
                        Toast.LENGTH_SHORT
                    ).show();
                    d.dismiss();
                }
            })
            .setNegativeButton(android.R.string.cancel, new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface d, int which) {
                    d.dismiss();
                }
            })
            .setOnDismissListener(new DialogInterface.OnDismissListener() {
                @Override
                public void onDismiss(DialogInterface d) {
                    if (!isFinishing()) {
                        finish();
                    }
                }
            })
            .create();

        dialog.show();
    }

    @Override
    protected void onDestroy() {
        if (dialog != null && dialog.isShowing()) {
            dialog.dismiss();
        }
        super.onDestroy();
    }
}
