package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import java.text.NumberFormat
import java.util.Locale

/** What the account is doing right now; its button waits meanwhile, so nothing runs twice. */
enum class AccountBusy(val label: String) { SigningIn("Signing in…"), BackingUp("Backing up…"), Restoring("Restoring…"), Deleting("Deleting…") }

/** Where the backup stood after its last run. Every state but [Diverged] and [Full] fixes itself; none of them stops logging. */
enum class BackupState { Idle, Offline, Unavailable, ServerBusy, Full, Expired, Diverged, Stuck, Off }

/**
 * The account as the screens show it. Signed out unless [signedIn]; [seq] is how many lines the backup holds when [backup] is
 * [BackupState.Diverged] (null when not known), and this phone's line that cannot be sent when it is [BackupState.Stuck]. [notice] is the last action's
 * one-off result, such as a restore's count or why a delete did not happen.
 */
data class AccountUi(
    val signedIn: Boolean = false,
    val email: String? = null,
    val name: String? = null,
    val busy: AccountBusy? = null,
    val backup: BackupState = BackupState.Idle,
    val lastBackup: String? = null,
    val seq: Long? = null,
    val notice: String? = null,
    /** The action [notice] answers, so it shows under that action's group; null for a sign-in's. */
    val noticeFrom: AccountBusy? = null,
    /** The server holds the most lifts it keeps for one person (10,000), so new sessions are not shared. */
    val liftsFull: Boolean = false,
)

/** What the account asks before it deletes or replaces anything, each saying exactly what goes. */
enum class AccountAsk(val title: String, val body: String, val action: String, val destructive: Boolean = true) {
    Restore("Restore from backup?", "Everything logged on this phone is replaced by your backup.", "Restore backup", destructive = false),
    UsePhone("Keep this phone's log?", "Your backup on the server is deleted, and this phone's log is backed up in its place.", "Replace backup"),
    DeleteBackup(
        "Delete your backup?",
        "The copy of your log on the server is deleted, and friends stop seeing your lifts. Your log on this phone stays. Neither comes back until you choose Back up now.",
        "Delete backup",
    ),
    DeleteAccount(
        "Delete your account?",
        "Your account, your backup, your friend code and your friends are deleted from the server, and you are signed out. Your log on this phone stays.",
        "Delete account",
    ),
}

/**
 * Settings, Account: who is signed in, the backup and its actions, signing out, and the two deletes. While a backup waits it fixes
 * itself, so Back up now takes no tap; while an action runs, the other rows keep their own color, faded.
 */
@Composable
fun AccountRows(
    ui: AccountUi, started: Boolean, onSignIn: () -> Unit, onSignOut: () -> Unit, onBackUp: () -> Unit, onAsk: (AccountAsk) -> Unit,
    onClose: () -> Unit = {},
) {
    val p = LocalPalette.current
    // A notice answers what was just done here, so it goes when the page does.
    DisposableEffect(Unit) { onDispose(onClose) }
    val idle = ui.busy == null
    fun dim(c: Color) = if (idle) c else c.copy(alpha = 0.4f)
    val off = Modifier.semantics { if (!idle) disabled() }
    Spacer(Modifier.height(Space.xxl))
    if (!ui.signedIn) {
        Group {
            GroupRow(first = true, onClick = onSignIn.takeIf { idle }) {
                Txt(if (ui.busy == AccountBusy.SigningIn) ui.busy.label else "Sign in with Google", Type.body, color = if (idle) p.accent else p.fg2)
            }
        }
        GroupFooter("Optional: signing in backs up your log and lets you add friends. Everything else works the same without it.")
        ui.notice?.let { GroupFooter(it) }
        return
    }
    Group {
        GroupRow(first = true) {
            Column(Modifier.weight(1f)) {
                Txt(ui.name ?: ui.email ?: "Signed in", Type.body, maxLines = 1)
                if (ui.name != null && ui.email != null) Txt(ui.email, Type.footnote, color = p.fg2, maxLines = 1)
            }
        }
    }
    GroupHeader("Backup")
    Group {
        val expired = ui.backup == BackupState.Expired
        val diverged = ui.backup == BackupState.Diverged
        val waits = ui.backup == BackupState.Offline || ui.backup == BackupState.Unavailable || ui.backup == BackupState.ServerBusy
        val backingUp = ui.busy?.takeIf { it == AccountBusy.BackingUp || it == AccountBusy.SigningIn }
        GroupRow(first = true, onClick = (if (expired) onSignIn else onBackUp).takeIf { idle && !waits && !diverged }) {
            Column(Modifier.weight(1f)) {
                when {
                    backingUp != null -> Txt(backingUp.label, Type.body, color = p.fg2)
                    diverged -> {}
                    else -> Txt(
                        if (expired) "Sign in again" else "Back up now", Type.body, Modifier.semantics { if (waits || !idle) disabled() },
                        dim(if (waits) p.fg else p.accent),
                    )
                }
                Txt(backupLine(ui, started), if (diverged && backingUp == null) Type.body else Type.footnote, color = if (ui.backup.problem) p.red else p.fg2)
            }
        }
        if (diverged) {
            ActionRow("Use the backup", "Replaces everything logged on this phone.", idle) { onAsk(AccountAsk.Restore) }
            // With nothing logged here, keeping this phone's log would only delete the backup.
            if (started) ActionRow("Keep this phone's log", "Deletes the backup and backs up this phone's log.", idle) { onAsk(AccountAsk.UsePhone) }
        } else if (ui.backup != BackupState.Off) {
            // Off means the backup was deleted here: there is nothing to restore.
            if (ui.busy == AccountBusy.Restoring) ActionRow(ui.busy.label, "Replaces everything logged on this phone.", false, p.fg2) {}
            else ActionRow("Restore from backup", "Replaces everything logged on this phone.", idle) { onAsk(AccountAsk.Restore) }
        }
    }
    val deleting = ui.noticeFrom == AccountBusy.Deleting
    if (!deleting) ui.notice?.let { GroupFooter(it) }
    Spacer(Modifier.height(Space.xxl))
    Group { GroupRow(first = true, onClick = onSignOut.takeIf { idle }) { Txt("Sign out", Type.body, off, dim(p.accent)) } }
    GroupFooter("Signing out keeps your backup and your log on this phone.")
    Spacer(Modifier.height(Space.xxl))
    Group {
        GroupRow(first = true, onClick = { onAsk(AccountAsk.DeleteBackup) }.takeIf { idle }) {
            if (ui.busy == AccountBusy.Deleting) Txt(ui.busy.label, Type.body, color = p.fg2) else Txt("Delete backup", Type.body, off, dim(p.red))
        }
        GroupRow(first = false, onClick = { onAsk(AccountAsk.DeleteAccount) }.takeIf { idle }) { Txt("Delete account", Type.body, off, dim(p.red)) }
    }
    if (deleting) ui.notice?.let { GroupFooter(it) }
}

/** A tappable action with a line of what it does under it: in accent, faded while another action runs, or in [color]. */
@Composable
private fun ActionRow(title: String, detail: String, enabled: Boolean, color: Color? = null, onClick: () -> Unit) {
    val p = LocalPalette.current
    GroupRow(first = false, onClick = onClick.takeIf { enabled }) {
        Column(Modifier.weight(1f)) {
            Txt(title, Type.body, Modifier.semantics { if (!enabled) disabled() }, color ?: if (enabled) p.accent else p.accent.copy(alpha = 0.4f))
            Txt(detail, Type.footnote, color = p.fg2)
        }
    }
}

/** The states that need the user to look: shown in red. The waits are not, since they fix themselves. */
val BackupState.problem get() = this == BackupState.Full || this == BackupState.Expired || this == BackupState.Diverged || this == BackupState.Stuck

/** One line under Back up now: when it last went up, or why it is waiting, always saying the log is safe here. */
fun backupLine(ui: AccountUi, started: Boolean = true): String {
    val last = ui.lastBackup?.let { "Last backed up $it." } ?: "Not backed up yet."
    return when (ui.backup) {
        BackupState.Idle -> last
        BackupState.Offline -> "Waiting for a connection. Your log is safe on this phone."
        BackupState.Unavailable -> "Waiting for the server. Your log is safe on this phone."
        BackupState.ServerBusy -> "The server is short of room, so backup waits a few hours. Your log is safe on this phone."
        BackupState.Full -> "Your backup is full (100,000 entries or 20 MB), so nothing more goes up. Your log is safe on this phone."
        BackupState.Expired -> "Signed out on the server. Sign in again to keep backing up."
        BackupState.Diverged -> {
            val of = ui.seq?.let { " of ${entries(it)}" }.orEmpty()
            if (started) "This phone's log and your backup$of differ. Choose which to keep." else "You have a backup$of. Restore it to use it on this phone."
        }
        BackupState.Stuck -> "Backup stopped at entry ${ui.seq?.let(::count) ?: "?"}, which it cannot send. Your log is safe on this phone."
        BackupState.Off -> "Off since you deleted your backup. Back up now turns it on again."
    }
}

private fun count(n: Long) = NumberFormat.getIntegerInstance(Locale.US).format(n)
private fun entries(n: Long) = "${count(n)} ${if (n == 1L) "entry" else "entries"}"

/** The sheet [AccountAsk] opens: what goes, and Cancel beside the action. */
@Composable
fun ColumnScope.AccountSheet(ask: AccountAsk, onCancel: () -> Unit, onConfirm: () -> Unit) {
    SheetTitle(ask.title, ask.body)
    CancelOr(ask.action, onCancel, destructive = ask.destructive, onAction = onConfirm)
}
