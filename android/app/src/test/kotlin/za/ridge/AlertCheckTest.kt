package za.ridge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class AlertCheckTest {
    private val owner = AlertCheck.ownerHash("1234567")
    private val signedIn =
        """{"personID":1234567,"profileID":"13307","authUserInfo":{"profileGroupId":11769}}"""
    private val watching = AlertCheck.enable(owner, listOf("a1", "a2"))

    private fun ok(body: String) = AlertHttp(200, body)

    private fun inbox(vararg alerts: Pair<String, Boolean>) = AlertCheck.inbox(
        ok(
            alerts.joinToString(",", """{"alerts":[""", "]}") { (code, read) ->
                """{"code":"$code","title":"Synthetic","read":"${if (read) "Y" else "N"}"}"""
            },
        ),
    )

    @Test
    fun aLiveSessionIsRecognisedByItsOwner() {
        assertSame(AlertReply.Signed, AlertCheck.session(ok(signedIn), owner))
        assertSame(
            AlertReply.OtherStudent,
            AlertCheck.session(ok(signedIn), AlertCheck.ownerHash("7654321")),
        )
    }

    @Test
    fun anEndedSessionIsNotAnotherStudent() {
        // The first is what UCT answers without a session, with status 200.
        for (body in listOf(
            """{"orgCode":"283"}""",
            """{"noSSOSession":true}""",
            """{"authGuardFailure":true}""",
            """{"personID":123,"profileID":"349","anonUser":"349"}""",
            """{"personID":0,"profileID":"13307"}""",
        )) {
            assertSame(body, AlertReply.SignedOut, AlertCheck.session(ok(body), owner))
        }
        for (status in listOf(302, 401, 403)) {
            assertSame(AlertReply.SignedOut, AlertCheck.session(AlertHttp(status, ""), owner))
        }
    }

    @Test
    fun anOutageSaysNothingAboutTheSession() {
        assertSame(AlertReply.Unavailable, AlertCheck.session(null, owner))
        assertSame(AlertReply.Unavailable, AlertCheck.session(AlertHttp(503, ""), owner))
        assertSame(AlertReply.Unavailable, AlertCheck.session(ok("<html>Closed</html>"), owner))
        assertSame(AlertReply.Unavailable, AlertCheck.session(ok("""{"type":"E"}"""), owner))
        assertSame(AlertReply.Unavailable, AlertCheck.inbox(ok("""{"unexpected":1}""")))
        // The inbox answers 500 when it has no person to look up.
        assertSame(AlertReply.Unavailable, AlertCheck.inbox(AlertHttp(500, """{"error":"x"}""")))
    }

    @Test
    fun anEndedSessionPausesAfterTwoAnswersSaysSoOnceAndStaysOn() {
        val first = AlertCheck.after(watching, AlertReply.SignedOut, 1)
        assertTrue(first.state.enabled)
        assertFalse(first.state.paused)
        assertNull(first.message)
        // Asked again at the next regular time: a short hiccup must not pause it.
        assertFalse(first.retry)

        val second = AlertCheck.after(first.state, AlertReply.SignedOut, 2)
        assertTrue(second.state.enabled)
        assertTrue(second.state.paused)
        assertSame(AlertMessage.Paused, second.message)
        assertFalse(second.retry)
        assertEquals(watching.known, second.state.known)

        val third = AlertCheck.after(second.state, AlertReply.SignedOut, 3)
        assertNull(third.message)
        assertTrue(third.state.enabled)
    }

    @Test
    fun oneEmptyAnswerBetweenGoodOnesDoesNotPause() {
        var state = AlertCheck.after(watching, AlertReply.SignedOut, 1).state
        state = AlertCheck.after(state, inbox("a1" to true), 2).state
        state = AlertCheck.after(state, AlertReply.SignedOut, 3).state
        assertFalse(state.paused)
    }

    @Test
    fun anOutageIsRetriedAndKeepsTheLastSuccess() {
        val good = AlertCheck.after(watching, inbox("a1" to true), 50).state
        val step = AlertCheck.after(good, AlertReply.Unavailable, 90)
        assertTrue(step.retry)
        assertTrue(step.state.failing)
        assertEquals(50, step.state.lastSuccess)
        assertNull(step.message)
        assertFalse(AlertCheck.after(step.state, inbox(), 95).state.failing)
    }

    @Test
    fun onlyUnreadNoticesThatWereNeverSeenAreAnnouncedOnce() {
        val reply = inbox("a1" to false, "a3" to false, "a4" to true)
        val step = AlertCheck.after(watching, reply, 10)
        assertEquals(AlertMessage.New(1, "a3"), step.message)
        assertEquals(10, step.state.lastSuccess)
        assertNull(AlertCheck.after(step.state, reply, 20).message)

    }

    @Test
    fun aLaterNotificationCountsWhatIsStillUnread() {
        val one = AlertCheck.after(watching, inbox("a3" to false), 1)
        val two = AlertCheck.after(one.state, inbox("a3" to false, "a4" to false), 2)
        assertEquals(AlertMessage.New(2, null), two.message)

        // a3 was read in another app meanwhile.
        val three = AlertCheck.after(two.state, inbox("a3" to true, "a4" to false), 3)
        assertNull(three.message)
        val rest = AlertCheck.after(three.state, inbox("a3" to true, "a4" to true), 4)
        assertSame(AlertMessage.AllRead, rest.message)
        assertNull(AlertCheck.after(rest.state, inbox("a4" to true), 5).message)

        // Opening Ridge starts the count again.
        val opened = AlertCheck.afterApp(two.state, owner, listOf("a3", "a4"))
        val next = AlertCheck.after(opened, inbox("a4" to false, "a7" to false), 6)
        assertEquals(AlertMessage.New(1, "a7"), next.message)
    }

    @Test
    fun bothSpellingsOfReadCount() {
        val reply = AlertCheck.inbox(
            ok("""{"alerts":[{"code":"x","isRead":true},{"code":"y","isRead":"Y"},{"code":7}]}"""),
        ) as AlertReply.Inbox
        assertEquals(listOf("x", "y", "7"), reply.codes)
        assertEquals(setOf("7"), reply.unread)
    }

    @Test
    fun aLongInboxIsNeverAnnouncedAgain() {
        val codes = (1..900).map { "n$it" }
        val state = AlertCheck.enable(owner, codes)
        val step = AlertCheck.after(state, AlertReply.Inbox(codes, codes.toSet()), 1)
        assertNull(step.message)
        val shorter = AlertCheck.after(step.state, AlertReply.Inbox(codes.take(10), emptySet()), 2)
        assertEquals(400, shorter.state.known.size)
    }

    @Test
    fun openingTheAppResumesTheSameStudentAndDropsAnotherOne() {
        val paused = watching.copy(paused = true, misses = 2, lastSuccess = 5)
        val back = AlertCheck.afterApp(paused, owner, listOf("a9"))
        assertFalse(back.paused)
        assertEquals(0, back.misses)
        assertEquals(5, back.lastSuccess)
        assertTrue("a9" in back.known)

        val other = AlertCheck.ownerHash("9")
        assertEquals(AlertState(), AlertCheck.afterApp(paused, other, listOf("b")))
        assertEquals(AlertState(), AlertCheck.after(watching, AlertReply.OtherStudent, 1).state)
        // Switched off stays off.
        assertFalse(AlertCheck.afterApp(AlertState(), owner, listOf("a9")).enabled)
    }
}
