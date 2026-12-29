package website.ctrlaltorion.opengriffies

import org.json.JSONArray
import org.json.JSONObject

/** Providers supported by away messages. "auto" picks one from the key shape. */
enum class AwayProvider(val label: String, val defaultModel: String, val baseURL: String) {
    auto("Auto (detect from key)", "mistral-small-latest", "https://api.mistral.ai/v1"),
    mistral("Mistral", "mistral-small-latest", "https://api.mistral.ai/v1"),
    openai("OpenAI", "gpt-4o-mini", "https://api.openai.com/v1"),
    anthropic("Anthropic", "claude-3-5-haiku-latest", ""),
    google("Google Gemini", "gemini-2.5-flash", ""),
    groq("Groq", "llama-3.3-70b-versatile", "https://api.groq.com/openai/v1"),
    openrouter("OpenRouter", "openrouter/auto", "https://openrouter.ai/api/v1"),
    deepseek("DeepSeek", "deepseek-chat", "https://api.deepseek.com/v1"),
    together("Together", "meta-llama/Meta-Llama-3.1-8B-Instruct-Turbo", "https://api.together.xyz/v1"),
    custom("Custom (OpenAI-compatible)", "", ""),
}

data class AwaySettings(
    val key: String,
    val provider: AwayProvider,
    val model: String,
    val customBase: String,
    val prompt: String,
)

data class AwayTurn(val role: String, val content: String)

/** Text generation for away messages. Port of the iOS app's AwayAI.swift. */
object AwayAI {
    fun detect(key: String): AwayProvider {
        val k = key.trim()
        return when {
            k.startsWith("sk-ant-") -> AwayProvider.anthropic
            k.startsWith("AIza") -> AwayProvider.google
            k.startsWith("gsk_") -> AwayProvider.groq
            k.startsWith("sk-or-") -> AwayProvider.openrouter
            k.startsWith("sk-") -> AwayProvider.openai
            else -> AwayProvider.mistral
        }
    }

    fun resolve(provider: AwayProvider, key: String): AwayProvider =
        if (provider == AwayProvider.auto) detect(key) else provider

    /** Chat history as model turns, oldest first, ending with the incoming message. */
    fun turns(messages: List<Message>, limit: Int = 16): List<AwayTurn> {
        val out = ArrayList<AwayTurn>()
        for (m in messages.takeLast(limit)) {
            val text = (m.text ?: "").trim()
            val content = if (text.isEmpty()) (if (m.image.isEmpty()) "" else "[sent a photo]") else text
            if (content.isEmpty()) continue
            val role = if (m.mine) "assistant" else "user"
            val last = out.lastOrNull()
            if (last != null && last.role == role) {
                out[out.size - 1] = AwayTurn(role, last.content + "\n" + content)
            } else {
                out.add(AwayTurn(role, content))
            }
        }
        while (out.firstOrNull()?.role != "user" && out.isNotEmpty()) out.removeAt(0)
        return out
    }

    suspend fun reply(to: List<AwayTurn>, settings: AwaySettings, maxTokens: Int = 256): String {
        if (to.isEmpty()) throw ApiError(400, "Nothing to reply to.")
        val provider = resolve(settings.provider, settings.key)
        return when (provider) {
            AwayProvider.anthropic -> anthropic(to, settings, provider, maxTokens)
            AwayProvider.google -> gemini(to, settings, provider, maxTokens)
            else -> openAICompat(to, settings, provider, maxTokens)
        }
    }

    private suspend fun openAICompat(turns: List<AwayTurn>, settings: AwaySettings, provider: AwayProvider, maxTokens: Int): String {
        val model = if (settings.model.isEmpty()) provider.defaultModel else settings.model
        if (model.isEmpty()) throw ApiError(400, "Enter a model name for the custom provider.")
        var base: String
        if (provider == AwayProvider.custom) {
            base = settings.customBase.trim()
            if (base.isEmpty()) throw ApiError(400, "Enter the API base URL for the custom provider.")
            val lower = base.lowercase()
            if (!(lower.startsWith("https://") || lower.startsWith("http://127.0.0.1") || lower.startsWith("http://localhost"))) {
                throw ApiError(400, "The custom base URL must start with https:// (or a local http:// server).")
            }
        } else {
            base = provider.baseURL
        }
        base = base.trimEnd('/')
        val messages = JSONArray()
        if (settings.prompt.isNotEmpty()) {
            messages.put(JSONObject().put("role", "system").put("content", settings.prompt))
        }
        for (turn in turns) {
            messages.put(JSONObject().put("role", if (turn.role == "assistant") "assistant" else "user").put("content", turn.content))
        }
        val payload = JSONObject()
            .put("model", model)
            .put("messages", messages)
            .put("max_tokens", maxTokens)
            .put("temperature", 0.75)
        val json = post(base + "/chat/completions", listOf("Authorization" to "Bearer " + settings.key), payload, provider.label)
        val content = json.optJSONArray("choices")?.optJSONObject(0)?.optJSONObject("message")?.str("content")
            ?: throw ApiError(502, "${provider.label} returned an unexpected response.")
        return clean(content)
    }

    private suspend fun anthropic(turns: List<AwayTurn>, settings: AwaySettings, provider: AwayProvider, maxTokens: Int): String {
        val model = if (settings.model.isEmpty()) provider.defaultModel else settings.model
        val messages = JSONArray()
        for (turn in turns) {
            messages.put(JSONObject().put("role", if (turn.role == "assistant") "assistant" else "user").put("content", turn.content))
        }
        val payload = JSONObject()
            .put("model", model)
            .put("max_tokens", maxTokens)
            .put("temperature", 0.75)
            .put("messages", messages)
        if (settings.prompt.isNotEmpty()) payload.put("system", settings.prompt)
        val json = post(
            "https://api.anthropic.com/v1/messages",
            listOf("x-api-key" to settings.key, "anthropic-version" to "2023-06-01"),
            payload, provider.label,
        )
        val blocks = json.optJSONArray("content") ?: throw ApiError(502, "${provider.label} returned an unexpected response.")
        val text = StringBuilder()
        for (i in 0 until blocks.length()) {
            val b = blocks.optJSONObject(i) ?: continue
            if (b.str("type") == "text") b.str("text")?.let { text.append(it) }
        }
        return clean(text.toString())
    }

    private suspend fun gemini(turns: List<AwayTurn>, settings: AwaySettings, provider: AwayProvider, maxTokens: Int): String {
        val model = if (settings.model.isEmpty()) provider.defaultModel else settings.model
        val encoded = java.net.URLEncoder.encode(model, "UTF-8").replace("+", "%20")
        val contents = JSONArray()
        for (turn in turns) {
            contents.put(
                JSONObject()
                    .put("role", if (turn.role == "assistant") "model" else "user")
                    .put("parts", JSONArray().put(JSONObject().put("text", turn.content))),
            )
        }
        val payload = JSONObject()
            .put("contents", contents)
            .put("generationConfig", JSONObject().put("maxOutputTokens", maxTokens).put("temperature", 0.75))
        if (settings.prompt.isNotEmpty()) {
            payload.put("systemInstruction", JSONObject().put("parts", JSONArray().put(JSONObject().put("text", settings.prompt))))
        }
        val url = "https://generativelanguage.googleapis.com/v1beta/models/$encoded:generateContent"
        val json = post(url, listOf("x-goog-api-key" to settings.key), payload, provider.label)
        val parts = json.optJSONArray("candidates")?.optJSONObject(0)?.optJSONObject("content")?.optJSONArray("parts")
            ?: throw ApiError(502, "${provider.label} returned an unexpected response.")
        val text = StringBuilder()
        for (i in 0 until parts.length()) parts.optJSONObject(i)?.str("text")?.let { text.append(it) }
        return clean(text.toString())
    }

    private suspend fun post(url: String, headers: List<Pair<String, String>>, payload: JSONObject, service: String): JSONObject {
        val all = ArrayList<Pair<String, String>>()
        all.add("Content-Type" to "application/json")
        all.add("Accept" to "application/json")
        all.add("User-Agent" to "opengriffies/1.0")
        all.addAll(headers)
        val result = try {
            HTTP.send("POST", url, all, payload.toString().toByteArray(Charsets.UTF_8), service)
        } catch (e: ApiError) {
            throw e
        }
        val json = result.json() ?: JSONObject()
        if (result.status == 200 || result.status == 201) return json
        val detail = apiMessage(json)
        if (result.status == 401 || result.status == 403) {
            throw ApiError(result.status, "$service refused the API key. Check the key in Away messages. $detail".trim())
        }
        if (detail.isNotEmpty()) throw ApiError(result.status, "$service: $detail")
        throw ApiError(if (result.status == 0) 502 else result.status, "$service returned an error (HTTP ${result.status}).")
    }

    private fun apiMessage(json: JSONObject): String {
        val errObj = json.optJSONObject("error")
        errObj?.str("message")?.takeIf { it.isNotEmpty() }?.let { return it.take(200) }
        (json.opt("error") as? String)?.takeIf { it.isNotEmpty() }?.let { return it.take(200) }
        for (key in listOf("message", "detail", "msg")) {
            json.str(key)?.takeIf { it.isNotEmpty() }?.let { return it.take(200) }
        }
        return ""
    }

    private fun clean(raw: String): String {
        var reply = raw.trim()
        for (prefix in listOf("assistant:", "assistant -", "user:", "ai:")) {
            if (reply.lowercase().startsWith(prefix)) {
                reply = reply.substring(prefix.length).trim()
            }
        }
        if (reply.isEmpty()) throw ApiError(502, "The AI returned an empty reply.")
        return reply.take(2000)
    }
}
