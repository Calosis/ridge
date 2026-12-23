package za.ridge

import java.security.MessageDigest
import org.json.JSONException
import org.json.JSONObject

/** An answer from UCT as it came over the network. */
internal class AlertHttp(val status: Int, val body: String)

/** What a reply means for the check. */
internal sealed interface AlertReply {
    /** The session is this student's. */
    object Signed : AlertReply

    /** UCT answered, but does not know who is asking. */
    object SignedOut : AlertReply

    /** Someone else is signed in on this phone now. */
    object OtherStudent : AlertReply

    /** Offline, an outage, or a page where data should be. Says nothing about the session. */
    object Unavailable : AlertReply

    /** The inbox. [unread] are the codes that are not read yet. */
    class Inbox(val codes: List<String>, val unread: Set<String>) : AlertReply
}

/** What Ridge remembers between two checks. Never a title, a text or a name. */
internal data class AlertState(
    val enabled: Boolean = false,
    /** A hash of the student's UCT person number. */
    val owner: String = "",
    /** Notices that need no announcement, the newest last. */
    val known: List<String> = emptyList(),
    /** Announced, and still unread when UCT last answered. */
    val waiting: List<String> = emptyList(),
    /** When UCT last answered with the inbox. 0 for never. */
    val lastSuccess: Long = 0,
    /** Replies in a row without a session. */
    val misses: Int = 0,
    val failing: Boolean = false,
    /** Waiting for the student to sign in again. Nothing is asked meanwhile. */
    val paused: Boolean = false,
)

internal sealed interface AlertMessage {
    /** [code] is set when there is exactly one. */
    data class New(val count: Int, val code: String?) : AlertMessage

    /** What was announced has been read somewhere else. */
    object AllRead : AlertMessage

    /** Said once, when the check pauses. */
    object Paused : AlertMessage
}

internal class AlertStep(
    val state: AlertState,
    val message: AlertMessage? = null,
    /** Worth asking again soon, instead of at the next regular time. */
    val retry: Boolean = false,
)

/**
 * The rules of the background check, without Android, so that they can be
 * tested on their own. They follow StudentPortal in lib/api/portal, which reads
 * the same two addresses while the app is open.
 */
internal object AlertCheck {
    private const val STUDENT_PROFILE = "13307"
    private const val STUDENT_GROUP = "11769"

    /**
     * One empty answer can be a hiccup at UCT. The second is asked for at the
     * next regular time, a quarter of an hour later or more, not right away.
     */
    private const val MISSES_BEFORE_PAUSE = 2
    private const val KEEP_KNOWN = 400
    private val signInRedirects = setOf(301, 302, 303, 307, 308, 401, 403)

    fun ownerHash(person: String): String = MessageDigest.getInstance("SHA-256")
        .digest(person.toByteArray())
        .joinToString("") { "%02x".format(it) }

    /**
     * Reads /campusm/sso/state. Without a session UCT still answers 200, with
     * nothing but {"orgCode":"283"}.
     */
    fun session(http: AlertHttp?, owner: String): AlertReply {
        val reply = json(http) { return it }
        val person = reply.optString("personID")
        val account = reply.optJSONObject("authUserInfo")
        val student = account == null || account.length() == 0 ||
            account.optString("profileGroupId") == STUDENT_GROUP
        val guest = reply.has("anonUser") && !reply.isNull("anonUser") &&
            reply.optString("anonUser").let { it.isNotEmpty() && it != "false" }
        if ((person.toLongOrNull() ?: 0) <= 0 ||
            reply.optString("profileID") != STUDENT_PROFILE ||
            guest || !student
        ) {
            return AlertReply.SignedOut
        }
        return if (ownerHash(person) == owner) AlertReply.Signed else AlertReply.OtherStudent
    }

    /** Reads /campusm/alerts/13307. */
    fun inbox(http: AlertHttp?): AlertReply {
        val reply = json(http) { return it }
        val alerts = reply.optJSONArray("alerts") ?: return AlertReply.Unavailable
        val codes = mutableListOf<String>()
        val unread = mutableSetOf<String>()
        for (i in 0 until alerts.length()) {
            val alert = alerts.optJSONObject(i) ?: continue
            val code = alert.optString("code")
            if (code.isEmpty()) continue
            codes += code
            val read = alert.optString("read") == "Y" ||
                alert.optString("isRead").let { it == "Y" || it == "true" }
            if (!read) unread += code
        }
        return AlertReply.Inbox(codes, unread)
    }

    private inline fun json(http: AlertHttp?, or: (AlertReply) -> Nothing): JSONObject {
        if (http == null) or(AlertReply.Unavailable)
        if (http.status in signInRedirects) or(AlertReply.SignedOut)
        if (http.status != 200) or(AlertReply.Unavailable)
        val reply = try {
            JSONObject(http.body)
        } catch (_: JSONException) {
            or(AlertReply.Unavailable)
        }
        if (reply.optBoolean("noSSOSession") || reply.optBoolean("authGuardFailure")) {
            or(AlertReply.SignedOut)
        }
        val error = if (reply.isNull("errorMsg")) "" else reply.optString("errorMsg")
        if (reply.optString("type") == "E" || (error.isNotEmpty() && error != "false")) {
            or(AlertReply.Unavailable)
        }
        return reply
    }

    fun enable(owner: String, codes: List<String>) =
        AlertState(enabled = true, owner = owner, known = remember(emptyList(), codes))

    /** After a check. [reply] is the first one that was not [AlertReply.Signed]. */
    fun after(state: AlertState, reply: AlertReply, now: Long): AlertStep {
        if (!state.enabled || state.paused) return AlertStep(state)
        return when (reply) {
            AlertReply.Signed, AlertReply.Unavailable ->
                AlertStep(state.copy(failing = true), retry = true)
            AlertReply.OtherStudent -> AlertStep(AlertState())
            AlertReply.SignedOut -> {
                val misses = state.misses + 1
                val pause = misses >= MISSES_BEFORE_PAUSE
                AlertStep(
                    state.copy(misses = misses, failing = false, paused = pause),
                    message = if (pause) AlertMessage.Paused else null,
                )
            }
            is AlertReply.Inbox -> {
                val new = reply.codes
                    .filter { it in reply.unread && it !in state.known }
                    .distinct()
                // One notification stands for all of them, so it counts them all.
                val waiting = state.waiting.filter { it in reply.unread } + new
                AlertStep(
                    state.copy(
                        known = remember(state.known, reply.codes),
                        waiting = waiting,
                        lastSuccess = now,
                        misses = 0,
                        failing = false,
                    ),
                    message = when {
                        new.isNotEmpty() -> AlertMessage.New(waiting.size, waiting.singleOrNull())
                        waiting.isEmpty() && state.waiting.isNotEmpty() -> AlertMessage.AllRead
                        else -> null
                    },
                )
            }
        }
    }

    /**
     * The app itself has read the inbox with a live session, so whatever paused
     * the check is over. Another student's session switches it off instead.
     */
    fun afterApp(state: AlertState, owner: String, codes: List<String>): AlertState = when {
        !state.enabled -> state
        state.owner != owner -> AlertState()
        else -> state.copy(
            known = remember(state.known, codes),
            waiting = emptyList(),
            misses = 0,
            failing = false,
            paused = false,
        )
    }

    /** Never forgets a notice that is still in the inbox, however long that is. */
    private fun remember(known: List<String>, codes: List<String>): List<String> {
        val current = codes.toSet()
        val older = known.filter { it !in current }
        return older.takeLast((KEEP_KNOWN - current.size).coerceAtLeast(0)) + current
    }
}
