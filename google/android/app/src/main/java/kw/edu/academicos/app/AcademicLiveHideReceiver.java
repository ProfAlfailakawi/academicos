package kw.edu.academicos.app;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** «إخفاء» on the card: hides this deadline's card on this device. It changes nothing about the project, its submission or any grade. */
public class AcademicLiveHideReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        AcademicLiveNotifier.hide(context, intent == null ? null : intent.getStringExtra("due"));
    }
}
