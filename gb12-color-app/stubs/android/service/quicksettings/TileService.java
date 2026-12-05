package android.service.quicksettings;

import android.app.Service;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.IBinder;

public class TileService extends Service {
    public Tile getQsTile() { return null; }
    public void onStartListening() {}
    public void onStopListening() {}
    public void onClick() {}
    public static void requestListeningState(Context context, ComponentName componentName) {}
    @Override
    public IBinder onBind(Intent intent) { return null; }
}
