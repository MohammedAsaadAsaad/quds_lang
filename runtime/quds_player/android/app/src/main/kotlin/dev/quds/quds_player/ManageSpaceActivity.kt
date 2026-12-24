package dev.quds.quds_player

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Launched directly by Android Settings -> Apps -> Quds Player -> Storage -> "Manage space".
 * Immediately forwards to MainActivity with the "open_storage_manager" flag so Quds Player
 * opens its built-in Package Storage & Data Manager screen.
 */
class ManageSpaceActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val launch = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            putExtra("open_storage_manager", true)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
        }
        startActivity(launch)
        finish()
    }
}
