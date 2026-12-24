package dev.quds.shell;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.widget.Toast;

/**
 * Ultra-lightweight standalone launcher trampoline (WebAPK-style shell) for a .qapp package.
 * Launches Quds Player's StandaloneHostActivity in its own dedicated Android Recents task
 * carrying the .qapp's title and icon, then immediately exits.
 */
public final class LaunchActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        try {
            ActivityInfo info = getPackageManager().getActivityInfo(
                    getComponentName(),
                    PackageManager.GET_META_DATA
            );
            Bundle meta = info.metaData;
            String pkgId = meta != null ? meta.getString("quds.pkg_id", "") : "";
            String qappPath = meta != null ? meta.getString("quds.qapp_path", "") : "";
            String appLabel = meta != null ? meta.getString("quds.app_label", "") : "";
            String hostPkg = meta != null ? meta.getString("quds.host_pkg", "dev.quds.quds_player") : "dev.quds.quds_player";
            if (hostPkg == null || hostPkg.isEmpty()) {
                hostPkg = "dev.quds.quds_player";
            }

            Intent launch = new Intent("dev.quds.quds_player.ACTION_LAUNCH_STANDALONE");
            launch.setComponent(new ComponentName(hostPkg, hostPkg + ".StandaloneHostActivity"));
            String safeUriHost = (pkgId != null && !pkgId.isEmpty()) ? Uri.encode(pkgId) : Uri.encode(getPackageName());
            launch.setData(Uri.parse("quds-standalone://" + safeUriHost));
            launch.putExtra("standalone_pkg_id", pkgId != null ? pkgId : "");
            launch.putExtra("standalone_qapp_path", qappPath != null ? qappPath : "");
            launch.putExtra("standalone_label", appLabel != null ? appLabel : "");
            launch.putExtra("standalone_shell_pkg", getPackageName());
            launch.addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK
                            | Intent.FLAG_ACTIVITY_NEW_DOCUMENT
            );
            startActivity(launch);
        } catch (Throwable t) {
            Toast.makeText(
                    this,
                    "يتطلب هذا التطبيق وجود مشغّل قدس (Quds Player) مثبّتاً على الجهاز.",
                    Toast.LENGTH_LONG
            ).show();
        }
        finish();
    }
}
