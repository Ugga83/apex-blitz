package cz.ugga.apexblitz;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.os.Build;
import android.util.ArraySet;

import androidx.annotation.NonNull;

import com.google.firebase.messaging.FirebaseMessaging;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Set;

/**
 * Push notifikace přes Firebase Cloud Messaging. Zprávy typu "notification" zobrazí systém sám (i když hra neběží),
 * hra proto jen získá token zařízení a pošle ho serveru.
 * Godot: var p = Engine.get_singleton("ApexPush"); p.request_permission(); p.get_token();
 * výsledek přijde signálem push_token(token: String, error: String).
 */
public class ApexPush extends GodotPlugin {
    private static final SignalInfo TOKEN = new SignalInfo("push_token", String.class, String.class);

    public ApexPush(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "ApexPush";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new ArraySet<>();
        s.add(TOKEN);
        return s;
    }

    /** Android 13+ vyžaduje za běhu povolení k zobrazování oznámení. */
    @UsedByGodot
    public void request_permission() {
        final Activity activity = getActivity();
        if (activity == null || Build.VERSION.SDK_INT < 33) {
            return;
        }
        if (activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            activity.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7301);
        }
    }

    /** true, pokud je zobrazování oznámení povolené (do Androidu 12 vždy). */
    @UsedByGodot
    public boolean has_permission() {
        final Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        if (Build.VERSION.SDK_INT < 33) {
            return true;
        }
        return activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED;
    }

    @UsedByGodot
    public void get_token() {
        try {
            FirebaseMessaging.getInstance().getToken().addOnCompleteListener(task -> {
                if (task.isSuccessful() && task.getResult() != null) {
                    emitSignal(TOKEN.getName(), task.getResult(), "");
                } else {
                    Exception e = task.getException();
                    emitSignal(TOKEN.getName(), "", e != null ? String.valueOf(e.getMessage()) : "failed");
                }
            });
        } catch (Exception e) {
            emitSignal(TOKEN.getName(), "", String.valueOf(e.getMessage()));
        }
    }
}
