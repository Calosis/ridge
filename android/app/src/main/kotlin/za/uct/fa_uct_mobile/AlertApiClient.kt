package za.uct.fa_uct_mobile

import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

internal object AlertApiClient {
    private const val ORIGIN = "https://uct.ombiel.co.uk"
    const val SESSION_URL = "$ORIGIN/campusm/sso/state"
    const val ALERTS_URL = "$ORIGIN/campusm/alerts/13307"

    fun session(cookies: String): JSONObject = get(SESSION_URL, cookies)

    fun alerts(cookies: String): JSONObject = get(ALERTS_URL, cookies)

    private fun get(url: String, cookies: String): JSONObject {
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.setRequestProperty("Cookie", cookies)
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-Requested-With", "XMLHttpRequest")
            if (connection.responseCode != 200) throw IllegalStateException("Session unavailable")
            val text = connection.inputStream.bufferedReader().use { it.readText() }
            if (text.length > 2000000) throw IllegalStateException("Response too large")
            return JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }
}
