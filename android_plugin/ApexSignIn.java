package cz.ugga.apexblitz;

import android.app.Activity;
import android.util.ArraySet;

import androidx.annotation.NonNull;
import androidx.core.content.ContextCompat;
import androidx.credentials.Credential;
import androidx.credentials.CredentialManager;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.CustomCredential;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.exceptions.GetCredentialCancellationException;
import androidx.credentials.exceptions.GetCredentialException;

import com.google.android.libraries.identity.googleid.GetGoogleIdOption;
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Set;

/**
 * Přihlášení přes Google účet v telefonu (Android Credential Manager), bez prohlížeče.
 * Godot: Engine.get_singleton("ApexSignIn").sign_in(web_client_id); výsledek přijde signálem
 * sign_in_result(id_token: String, error: String), error = "cancelled" pokud hráč okno zavřel.
 */
public class ApexSignIn extends GodotPlugin {
    private static final SignalInfo RESULT = new SignalInfo("sign_in_result", String.class, String.class);

    public ApexSignIn(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "ApexSignIn";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new ArraySet<>();
        s.add(RESULT);
        return s;
    }

    @UsedByGodot
    public void sign_in(String webClientId) {
        final Activity activity = getActivity();
        if (activity == null) {
            emitSignal(RESULT.getName(), "", "no_activity");
            return;
        }
        activity.runOnUiThread(() -> {
            try {
                GetGoogleIdOption option = new GetGoogleIdOption.Builder()
                        .setFilterByAuthorizedAccounts(false)
                        .setServerClientId(webClientId)
                        .setAutoSelectEnabled(false)
                        .build();
                GetCredentialRequest request = new GetCredentialRequest.Builder()
                        .addCredentialOption(option)
                        .build();
                CredentialManager.create(activity).getCredentialAsync(
                        activity, request, null, ContextCompat.getMainExecutor(activity),
                        new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                            @Override
                            public void onResult(GetCredentialResponse response) {
                                Credential c = response.getCredential();
                                if (c instanceof CustomCredential
                                        && GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL.equals(c.getType())) {
                                    String token = GoogleIdTokenCredential.createFrom(c.getData()).getIdToken();
                                    emitSignal(RESULT.getName(), token, "");
                                } else {
                                    emitSignal(RESULT.getName(), "", "unsupported_credential");
                                }
                            }

                            @Override
                            public void onError(GetCredentialException e) {
                                String err = e instanceof GetCredentialCancellationException
                                        ? "cancelled" : e.getClass().getSimpleName() + ": " + e.getMessage();
                                emitSignal(RESULT.getName(), "", err);
                            }
                        });
            } catch (Exception e) {
                emitSignal(RESULT.getName(), "", e.getClass().getSimpleName() + ": " + e.getMessage());
            }
        });
    }
}
