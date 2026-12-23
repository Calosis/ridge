package za.ridge

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

internal object AlertApiClient {
    private const val ORIGIN = "https://uct.ombiel.co.uk"
    const val SESSION_URL = "$ORIGIN/campusm/sso/state"
    const val ALERTS_URL = "$ORIGIN/campusm/alerts/13307"

    /** The browser identity the session was made with. See lib/core/uct_sso.dart. */
    private const val USER_AGENT =
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
    private const val MOST_CHARACTERS = 2_000_000

    /** An answer, and the cookies UCT renewed with it. */
    class Answer(val http: AlertHttp, val cookies: List<String>)

    /** Null when UCT could not be reached or did not finish its answer. */
    fun get(url: String, cookies: String): Answer? {
        var connection: HttpURLConnection? = null
        try {
            connection = URL(url).openConnection() as HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.setRequestProperty("Cookie", cookies)
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-Requested-With", "XMLHttpRequest")
            connection.setRequestProperty("User-Agent", USER_AGENT)
            val status = connection.responseCode
            val body = if (status == 200) read(connection) ?: return null else ""
            val renewed = connection.headerFields
                .filterKeys { it.equals("Set-Cookie", ignoreCase = true) }
                .values.flatten()
            return Answer(AlertHttp(status, body), renewed)
        } catch (_: IOException) {
            return null
        } finally {
            connection?.disconnect()
        }
    }

    /** A public page, asked for without cookies or anything about the student. */
    fun getPublic(url: String): String? {
        var connection: HttpURLConnection? = null
        try {
            connection = URL(url).openConnection() as HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.setRequestProperty("Accept", "text/html")
            // The same as lib/data/live/live_data.dart.
            connection.setRequestProperty(
                "User-Agent",
                "Mozilla/5.0 (compatible; CampusReader/1.0)",
            )
            return if (connection.responseCode == 200) read(connection) else null
        } catch (_: IOException) {
            return null
        } finally {
            connection?.disconnect()
        }
    }

    private fun read(connection: HttpURLConnection): String? {
        val text = StringBuilder()
        connection.inputStream.bufferedReader().use { reader ->
            val buffer = CharArray(8192)
            while (true) {
                val count = reader.read(buffer)
                if (count < 0) return text.toString()
                text.append(buffer, 0, count)
                if (text.length > MOST_CHARACTERS) return null
            }
        }
    }
}
