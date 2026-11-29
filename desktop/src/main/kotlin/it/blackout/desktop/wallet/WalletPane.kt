package it.blackout.desktop

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import app.shinobu.mesh.AppState
import app.shinobu.mesh.GhostButton
import app.shinobu.mesh.MainActivity
import app.shinobu.mesh.Payments
import app.shinobu.mesh.WalletBody

/** The wallet's section in the middle pane: its title, then the wallet's shared screens (app.shinobu.mesh.WalletScreens). */
@Composable
internal fun WalletPane(s: AppState, a: MainActivity) {
    val st = Payments.state
    Column {
        PaneTitle("Wallet") {
            if (st is Payments.State.Open) GhostButton(if (Payments.reading) "Reading…" else "Refresh", enabled = !Payments.reading) { Payments.refresh() }
        }
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 12.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            WalletBody(a)
        }
    }
}
