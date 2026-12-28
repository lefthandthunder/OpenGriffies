package website.chillboyzclub.fagbook

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

enum class LocationMode { home, live, pin }

private const val ANONYMOUS_EMAIL = "Anonymous burner"

class AppModel(context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("fagbook", Context.MODE_PRIVATE)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    private val sniffies = SniffiesClient(
        prefs.getString("sniffies", null)?.let { SniffiesSession.fromJson(it) },
    ) { save("sniffies", it?.toJson()?.toString()) }

    /** Temporary anonymous Sniffies burner. Kept apart from the main session. */
    private val sniffiesAnon = SniffiesClient(
        prefs.getString("sniffiesAnon", null)?.let { SniffiesSession.fromJson(it) },
    ) { save("sniffiesAnon", it?.toJson()?.toString()) }

    private val grindr = GrindrClient(
        prefs.getString("grindr", null)?.let { GrindrSession.fromJson(it) },
    ) { save("grindr", it?.toJson()?.toString()) }

    /** The client that the grid, chats, profiles and messages use now. */
    val activeSniffies: SniffiesClient get() = if (anonymousMode) sniffiesAnon else sniffies
    val hasAnonymousBurner: Boolean get() = sniffiesAnon.signedIn

    var anonymousMode by mutableStateOf(prefs.getBoolean("anonymousMode", false) && sniffiesAnon.signedIn)
        private set

    fun sniffiesClient(): SniffiesClient = activeSniffies

    var sniffiesEmail by mutableStateOf(
        when {
            anonymousMode -> if (sniffiesAnon.signedIn) ANONYMOUS_EMAIL else null
            sniffies.signedIn -> sniffies.email
            else -> null
        },
    )
    var grindrEmail by mutableStateOf(grindr.email?.takeIf { grindr.signedIn })

    // Blocked pairs screen
    var blockedPairs by mutableStateOf<List<BlockedPairProfile>>(emptyList())
        private set
    var blockedPairsLoading by mutableStateOf(false)
        private set
    var blockedPairsWarning by mutableStateOf<String?>(null)
        private set
    var cards by mutableStateOf<List<Card>>(emptyList())
    var conversations by mutableStateOf<List<Conversation>>(emptyList())
    private val inboxPinsKey = "localInboxPins.v1"
    var inboxPins by mutableStateOf(prefs.getStringSet(inboxPinsKey, emptySet()).orEmpty().toSet())
        private set
    // Main-dispatcher generation; switching away and back still invalidates an old pass.
    var sniffiesInboxGeneration by mutableStateOf(0L)
        private set
    private var fetchedInboxAccounts by mutableStateOf<Map<Source, String>>(emptyMap())
    var gridWarnings by mutableStateOf<List<String>>(emptyList())
    var chatWarnings by mutableStateOf<List<String>>(emptyList())
    var loadingGrid by mutableStateOf(false)
    var loadingChats by mutableStateOf(false)
    var gridLoadedOnce by mutableStateOf(false)
    var updatingLocation by mutableStateOf(false)
    var notice by mutableStateOf<String?>(null)

    var communityPosts by mutableStateOf<List<CommunityPost>>(emptyList())
    var communityWarnings by mutableStateOf<List<String>>(emptyList())
    var loadingCommunity by mutableStateOf(false)

    var places by mutableStateOf<List<Place>>(emptyList())
    var placeWarnings by mutableStateOf<List<String>>(emptyList())
    var loadingPlaces by mutableStateOf(false)

    var grindrViews by mutableStateOf<GrindrViews?>(null)
    var loadingViews by mutableStateOf(false)
    var viewsWarning by mutableStateOf<String?>(null)
    private var rawViews: GrindrViews? = null
    private var viewsFetchedAt: Long = 0L

    var harem by mutableStateOf<List<HaremProfile>>(emptyList())
        private set

    var filters by mutableStateOf(GridFilters.fromJson(prefs.getString("gridFilters", null)))
        private set
    private var grindrFilterKey = filters.grindrKey
    private var filterJob: kotlinx.coroutines.Job? = null

    // Settings
    var privacyMode by mutableStateOf(prefs.getBoolean("privacyMode", false))
        private set
    var networkLogos by mutableStateOf(prefs.getBoolean("networkLogos", true))
        private set
    var backgroundActive by mutableStateOf(prefs.getBoolean("backgroundActive", true))
        private set
    var widgetTheme by mutableStateOf(prefs.getString("widgetTheme", "steel") ?: "steel")
        private set
    var barkEnabled by mutableStateOf(prefs.getBoolean("barkEnabled", true))
        private set
    var barkShowPreview by mutableStateOf(prefs.getBoolean("barkShowPreview", true))
        private set
    var barkKey by mutableStateOf(prefs.getString("barkKey", "") ?: "")
        private set
    var barkServer by mutableStateOf(prefs.getString("barkServer", "") ?: "")
        private set
    var awayEnabled by mutableStateOf(prefs.getBoolean("awayEnabled", false))
        private set
    var individualAIEnabled by mutableStateOf(prefs.getBoolean("individualAIEnabled", false))
        private set
    /** Conversation ids with their own AI auto-reply switch turned on. */
    var individualChats by mutableStateOf(prefs.getStringSet("individualAIOn", emptySet())?.toSet() ?: emptySet())
        private set
    var awayProvider by mutableStateOf(
        runCatching { AwayProvider.valueOf(prefs.getString("awayProvider", "auto") ?: "auto") }.getOrDefault(AwayProvider.auto),
    )
        private set
    var awayPrompt by mutableStateOf(prefs.getString("awayPrompt", "") ?: "")
        private set
    var awayModel by mutableStateOf(prefs.getString("awayModel", "") ?: "")
        private set
    var awayBase by mutableStateOf(prefs.getString("awayBase", "") ?: "")
        private set
    var awayKey by mutableStateOf(prefs.getString("awayKey", "") ?: "")
        private set

    var locationMode by mutableStateOf(
        runCatching { LocationMode.valueOf(prefs.getString("locationMode", "home") ?: "home") }.getOrDefault(LocationMode.home),
    )
        private set
    var livePoint by mutableStateOf(
        run {
            if (prefs.contains("liveLat") && prefs.contains("liveLng")) {
                LatLng(prefs.getFloat("liveLat", 0f).toDouble(), prefs.getFloat("liveLng", 0f).toDouble())
            } else {
                null
            }
        },
    )
        private set

    private var gridAgain = false
    private var awayInFlight = HashSet<String>()

    init {
        if (prefs.getBoolean("anonymousMode", false) && !sniffiesAnon.signedIn) {
            prefs.edit().putBoolean("anonymousMode", false).apply()
        }
        loadHarem()
        WidgetSync.sync(appContext, this)
    }

    private fun save(key: String, value: String?) {
        prefs.edit().apply {
            if (value == null) remove(key) else putString(key, value)
        }.apply()
    }

    val signedInAnywhere: Boolean get() = sniffiesEmail != null || grindrEmail != null
    val unreadTotal: Int get() = conversations.sumOf { it.unread }
    val visibleCards: List<Card> get() = cards.filter { filters.matches(it) }
    val hasAIKey: Boolean get() = awayKey.trim().isNotEmpty()

    private fun syncAccounts() {
        sniffiesEmail = when {
            anonymousMode -> if (sniffiesAnon.signedIn) ANONYMOUS_EMAIL else null
            sniffies.signedIn -> sniffies.email
            else -> null
        }
        grindrEmail = if (grindr.signedIn) grindr.email else null
    }

    private fun regularInboxAccount(source: Source): String? = when (source) {
        Source.sniffies -> sniffies.inboxAccountId.takeIf { !anonymousMode && sniffiesEmail != null }
        Source.grindr -> grindr.profileId.takeIf { grindrEmail != null && grindr.signedIn && it.isNotEmpty() }
    }

    fun inboxPinKey(conversation: Conversation): String? {
        val account = regularInboxAccount(conversation.source) ?: return null
        if (fetchedInboxAccounts[conversation.source] != account || conversation.conversationId.isEmpty()) return null
        return "${conversation.source.name}:${account.toByteArray(Charsets.UTF_8).size}:$account${conversation.conversationId}"
    }

    fun setInboxPinned(pinned: Boolean, conversation: Conversation, expectedKey: String) {
        if (inboxPinKey(conversation) != expectedKey || conversations.none {
                it.source == conversation.source && it.conversationId == conversation.conversationId
            }) return
        inboxPins = if (pinned) inboxPins + expectedKey else inboxPins - expectedKey
        prefs.edit().putStringSet(inboxPinsKey, inboxPins).apply()
    }

    /** A call that came back 401 means that account's session is gone. */
    private fun noteAuthFailure(error: Throwable, source: Source) {
        if (error !is ApiError || error.status != 401) return
        if (source == Source.grindr) {
            grindr.logout()
            syncAccounts()
            return
        }
        if (anonymousMode) {
            // The burner ended. Drop it and bring the main Sniffies account back.
            anonymousMode = false
            prefs.edit().putBoolean("anonymousMode", false).apply()
            sniffiesAnon.logout()
            clearSniffiesData()
            syncAccounts()
            notice = "The anonymous session ended. Your main account is back."
            if (sniffies.signedIn) {
                refreshGrid()
                refreshChats()
            }
            return
        }
        invalidateSniffiesInbox()
        sniffies.logout()
        syncAccounts()
    }

    // MARK: Settings

    fun updatePrivacyMode(on: Boolean) {
        privacyMode = on
        prefs.edit().putBoolean("privacyMode", on).apply()
    }

    fun updateBarkEnabled(on: Boolean) {
        barkEnabled = on
        prefs.edit().putBoolean("barkEnabled", on).apply()
    }

    fun updateBarkShowPreview(on: Boolean) {
        barkShowPreview = on
        prefs.edit().putBoolean("barkShowPreview", on).apply()
    }

    fun updateNetworkLogos(on: Boolean) {
        networkLogos = on
        prefs.edit().putBoolean("networkLogos", on).apply()
        WidgetSync.sync(appContext, this)
    }

    fun updateBackgroundActive(on: Boolean) {
        backgroundActive = on
        prefs.edit().putBoolean("backgroundActive", on).apply()
    }

    fun updateWidgetTheme(theme: String) {
        widgetTheme = theme
        prefs.edit().putString("widgetTheme", theme).apply()
        WidgetSync.sync(appContext, this)
    }

    fun updateBarkKey(value: String) {
        barkKey = value
        prefs.edit().putString("barkKey", value).apply()
    }

    fun updateBarkServer(value: String) {
        barkServer = value
        prefs.edit().putString("barkServer", value).apply()
    }

    fun updateAwayEnabled(on: Boolean) {
        awayEnabled = on
        prefs.edit().putBoolean("awayEnabled", on).apply()
        if (on) armAway() else disarmAway()
    }

    fun updateIndividualAIEnabled(on: Boolean) {
        individualAIEnabled = on
        prefs.edit().putBoolean("individualAIEnabled", on).apply()
        if (on) rearmIndividualAI()
    }

    fun updateAwayProvider(provider: AwayProvider) {
        awayProvider = provider
        prefs.edit().putString("awayProvider", provider.name).apply()
    }

    fun updateAwayKey(value: String) {
        awayKey = value.trim()
        prefs.edit().putString("awayKey", awayKey).apply()
    }

    fun updateAwayPrompt(value: String) {
        awayPrompt = value
        prefs.edit().putString("awayPrompt", value).apply()
    }

    fun updateAwayModel(value: String) {
        awayModel = value
        prefs.edit().putString("awayModel", value).apply()
    }

    fun updateAwayBase(value: String) {
        awayBase = value
        prefs.edit().putString("awayBase", value).apply()
    }

    // MARK: Filters

    fun updateFilters(new: GridFilters) {
        val old = filters
        if (new == old) return
        val updated = new.withKey()
        filters = updated
        prefs.edit().putString("gridFilters", updated.toJson().toString()).apply()
        if (updated.grindrKey != grindrFilterKey && grindrEmail != null) {
            filterJob?.cancel()
            filterJob = scope.launch {
                delay(600)
                refreshGrid()
            }
        }
    }

    fun resetFilters() = updateFilters(GridFilters())

    // MARK: Accounts

    suspend fun signIn(source: Source, email: String, password: String) {
        if (source == Source.sniffies && !anonymousMode) invalidateSniffiesInbox()
        when (source) {
            Source.sniffies -> sniffies.login(email, password)
            Source.grindr -> grindr.login(email, password)
        }
        if (source == Source.sniffies && !anonymousMode) invalidateSniffiesInbox()
        syncAccounts()
        if (source == Source.grindr && locationMode != LocationMode.home) {
            livePoint?.let { point ->
                try { moveGrindr(point.lat, point.lng) } catch (e: Exception) { /* best effort */ }
            }
        }
        refreshAll()
    }

    suspend fun sendGrindrCode(countryCode: String, phoneNumber: String): String =
        grindr.sendVerificationCode(countryCode, phoneNumber)

    suspend fun verifyGrindrCode(countryCode: String, phoneNumber: String, code: String) {
        grindr.verifyCode(countryCode, phoneNumber, code)
        syncAccounts()
        refreshAll()
    }

    fun cancelGrindrVerification() {
        grindr.clearVerification()
    }

    /** Finish a Sniffies sign-in with cookies from the in-app browser. */
    suspend fun signInSniffiesWithCookies(cookies: Map<String, String>, email: String) {
        if (!anonymousMode) invalidateSniffiesInbox()
        sniffies.loginWithCookies(cookies, email)
        if (!anonymousMode) invalidateSniffiesInbox()
        syncAccounts()
        refreshAll()
    }

    // MARK: Anonymous mode

    /** Save the anonymous burner from the browser setup. Does not turn mode on by itself. */
    suspend fun saveAnonymousBurner(cookies: Map<String, String>) {
        if (anonymousMode) invalidateSniffiesInbox()
        sniffiesAnon.loginWithCookies(cookies, ANONYMOUS_EMAIL)
        if (anonymousMode) invalidateSniffiesInbox()
        if (!sniffiesAnon.signedIn) throw ApiError(502, "Sniffies did not accept the anonymous burner.")
    }

    /** Switch from the main Sniffies account to the burner. The main session stays saved. */
    suspend fun enableAnonymousMode() {
        if (!sniffiesAnon.signedIn) throw ApiError(400, "Create the anonymous burner first.")
        if (anonymousMode) return
        anonymousMode = true
        prefs.edit().putBoolean("anonymousMode", true).apply()
        clearSniffiesData()
        syncAccounts()
        refreshAll()
    }

    /** Save the burner from the browser, then turn Anonymous mode on. */
    suspend fun enableAnonymousWithCookies(cookies: Map<String, String>) {
        saveAnonymousBurner(cookies)
        enableAnonymousMode()
    }

    /** Turn Anonymous mode off, delete the burner, and restore the main Sniffies account. */
    suspend fun disableAnonymousMode() {
        val wasOn = anonymousMode
        anonymousMode = false
        prefs.edit().putBoolean("anonymousMode", false).apply()
        clearSniffiesData()
        sniffiesAnon.endSession()
        syncAccounts()
        if (wasOn && sniffies.signedIn) refreshAll()
    }

    /** Delete the burner without changing Anonymous mode (used if it is no longer needed). */
    suspend fun forgetAnonymousBurner() {
        if (anonymousMode) {
            disableAnonymousMode()
            return
        }
        sniffiesAnon.endSession()
    }

    private fun invalidateSniffiesInbox() {
        sniffiesInboxGeneration++
        communityPosts = emptyList()
        communityWarnings = emptyList()
        fetchedInboxAccounts = fetchedInboxAccounts - Source.sniffies
        conversations = conversations.filter { it.source != Source.sniffies }
        chatWarnings = chatWarnings.filterNot { it.startsWith("Sniffies: ") }
    }

    private fun clearSniffiesData() {
        invalidateSniffiesInbox()
        cards = cards.filter { it.source != Source.sniffies }
        gridWarnings = emptyList()
        chatWarnings = emptyList()
        places = emptyList()
        placeWarnings = emptyList()
        communityPosts = emptyList()
        communityWarnings = emptyList()
        gridLoadedOnce = false
        blockedPairs = emptyList()
        blockedPairsWarning = null
        blockedPairsLoading = false
        WidgetSync.sync(appContext, this)
    }

    // MARK: Blocked pairs

    /** Load the blocked pair list from the main account, then profile info with the anonymous burner. */
    suspend fun loadBlockedPairs() {
        if (!sniffies.signedIn) {
            blockedPairs = emptyList()
            blockedPairsWarning = "Sign in to your Sniffies account to see blocked pairs."
            return
        }
        if (blockedPairsLoading) return
        blockedPairsLoading = true
        blockedPairsWarning = null
        try {
            val ids = sniffies.blockedUserIds()
            if (ids.isEmpty()) {
                blockedPairs = emptyList()
                return
            }
            if (!sniffiesAnon.signedIn) {
                blockedPairs = ids.map { BlockedPairProfile(it, null, "Needs an anonymous burner") }
                blockedPairsWarning = "Create an anonymous burner to load profile info for these blocked pairs."
                return
            }
            val gate = Semaphore(3)
            val results = coroutineScope {
                ids.map { id ->
                    async {
                        gate.withPermit {
                            try {
                                BlockedPairProfile(id, sniffiesAnon.profile(id, null), null)
                            } catch (e: Exception) {
                                if (e is ApiError && e.status == 401 && anonymousMode) noteAuthFailure(e, Source.sniffies)
                                BlockedPairProfile(id, null, e.message ?: "Could not load this profile.")
                            }
                        }
                    }
                }.map { it.await() }
            }
            blockedPairs = results
            if (results.any { it.profile == null }) {
                blockedPairsWarning = "Some blocked profiles could not be loaded."
            }
        } catch (e: Exception) {
            blockedPairsWarning = e.message ?: "Could not load blocked pairs."
            if (e is ApiError) noteAuthFailure(e, Source.sniffies)
        } finally {
            blockedPairsLoading = false
        }
    }

    suspend fun signOut(source: Source) {
        if (source == Source.sniffies && anonymousMode) {
            disableAnonymousMode()
            return
        }
        when (source) {
            Source.sniffies -> {
                invalidateSniffiesInbox()
                sniffies.logout()
            }
            Source.grindr -> grindr.logout()
        }
        syncAccounts()
        cards = cards.filter { it.source != source }
        conversations = conversations.filter { it.source != source }
        if (source == Source.sniffies) {
            places = emptyList()
            communityPosts = emptyList()
        } else {
            rawViews = null
            grindrViews = null
            viewsWarning = null
            viewsFetchedAt = 0L
        }
        WidgetSync.sync(appContext, this)
    }

    // MARK: Location

    private fun gridPoint(): LatLng? {
        if (locationMode != LocationMode.home) livePoint?.let { return it }
        return activeSniffies.homeCoords
    }

    private fun grindrGeohash(): String {
        val point = gridPoint()
        if (point != null) {
            if (activeSniffies.country == "GB" || Geohash.inUK(point.lat, point.lng)) {
                throw ApiError(400, "Grindr locks accounts when a location is set in the UK, so those profiles stay off this grid.")
            }
            return Geohash.encode(point.lat, point.lng)
        }
        grindr.savedGeohash?.let { return it }
        throw ApiError(400, "Turn on Live location so Grindr knows where you are.")
    }

    private suspend fun moveGrindr(lat: Double, lng: Double): String? {
        if (!grindr.signedIn) return null
        if (activeSniffies.country == "GB" || Geohash.inUK(lat, lng)) {
            return "Grindr locks accounts when a location is set in the UK, so Grindr stays where it was."
        }
        grindr.moveAccount(Geohash.encode(lat, lng))
        return null
    }

    /** Move both accounts to a point and centre the grid there. */
    suspend fun usePoint(lat: Double, lng: Double, mode: LocationMode) {
        if (lat !in -90.0..90.0 || lng !in -180.0..180.0) {
            notice = "That point is not on the map."
            return
        }
        updatingLocation = true
        try {
            if (activeSniffies.signedIn) activeSniffies.moveAccount(lat, lng)
            val warning = try { moveGrindr(lat, lng) } catch (e: Exception) {
                if (e is ApiError && e.status == 401) noteAuthFailure(e, Source.grindr)
                "Grindr: ${e.message}"
            }
            livePoint = LatLng(lat, lng)
            locationMode = mode
            prefs.edit()
                .putString("locationMode", mode.name)
                .putFloat("liveLat", lat.toFloat())
                .putFloat("liveLng", lng.toFloat())
                .apply()
            notice = warning
            refreshGrid()
        } catch (e: Exception) {
            if (e is ApiError && e.status == 401) noteAuthFailure(e, Source.sniffies)
            notice = e.message
        } finally {
            updatingLocation = false
        }
    }

    /** Use a point chosen on the map; throws ApiError on failure. */
    suspend fun usePinnedLocation(lat: Double, lng: Double) {
        if (lat !in -90.0..90.0 || lng !in -180.0..180.0) throw ApiError(400, "That point is not on the map.")
        updatingLocation = true
        try {
            if (activeSniffies.signedIn) activeSniffies.moveAccount(lat, lng)
            val warning = try { moveGrindr(lat, lng) } catch (e: Exception) {
                if (e is ApiError && e.status == 401) noteAuthFailure(e, Source.grindr)
                "Grindr: ${e.message}"
            }
            livePoint = LatLng(lat, lng)
            locationMode = LocationMode.pin
            prefs.edit()
                .putString("locationMode", LocationMode.pin.name)
                .putFloat("liveLat", lat.toFloat())
                .putFloat("liveLng", lng.toFloat())
                .apply()
            notice = warning
            refreshGrid()
        } finally {
            updatingLocation = false
        }
    }

    /** Where the map should open: the current point, else the account location. */
    suspend fun mapStart(): LatLng? {
        gridPoint()?.let { return it }
        return activeSniffies.homeCoords
    }

    /** Go back to the Sniffies account's own location. */
    suspend fun useHomeLocation() {
        locationMode = LocationMode.home
        livePoint = null
        prefs.edit().remove("locationMode").remove("liveLat").remove("liveLng").apply()
        activeSniffies.homeCoords?.let { home ->
            notice = try { moveGrindr(home.lat, home.lng) } catch (e: Exception) { null }
        }
        refreshGrid()
    }

    // MARK: Grid and chats

    suspend fun refreshAll() {
        val grid = scope.async { refreshGridSuspend() }
        val chats = scope.async { refreshChatsSuspend() }
        grid.await()
        chats.await()
        refreshGrindrViews()
    }

    /** One inbox pass, for the background keeper service. */
    suspend fun pollInboxNow() {
        refreshChatsSuspend()
    }

    fun refreshGrid() {
        scope.launch { refreshGridSuspend() }
    }

    fun refreshChats() {
        scope.launch { refreshChatsSuspend() }
    }

    private suspend fun refreshGridSuspend() {
        if (!signedInAnywhere) return
        if (loadingGrid) {
            gridAgain = true
            return
        }
        var again = true
        while (again) {
            gridAgain = false
            loadGrid()
            again = gridAgain
        }
    }

    private suspend fun loadGrid() {
        loadingGrid = true
        val previous = cards
        try {
            val all = ArrayList<Card>()
            val warnings = ArrayList<String>()
            val point = gridPoint()
            if (activeSniffies.signedIn) {
                try {
                    all += activeSniffies.grid(point)
                } catch (e: Exception) {
                    warnings += "Sniffies: ${e.message}"
                    noteAuthFailure(e, Source.sniffies)
                    all += previous.filter { it.source == Source.sniffies }
                }
            }
            if (grindr.signedIn) {
                val wanted = filters
                try {
                    all += grindr.grid(grindrGeohash(), wanted)
                    grindrFilterKey = wanted.grindrKey
                } catch (e: Exception) {
                    warnings += "Grindr: ${e.message}"
                    noteAuthFailure(e, Source.grindr)
                    all += previous.filter { it.source == Source.grindr }
                }
            }
            all.sortBy { it.distanceMiles ?: Double.POSITIVE_INFINITY }
            cards = all
            gridWarnings = warnings
            regrindViews()
        } finally {
            loadingGrid = false
            gridLoadedOnce = true
            WidgetSync.sync(appContext, this)
        }
    }

    private suspend fun refreshChatsSuspend() {
        if (!signedInAnywhere || loadingChats) return
        loadingChats = true
        try {
            // If a mode switch hit the busy guard, refresh the new session now.
            do {
                val generation = sniffiesInboxGeneration
                loadChats(generation)
            } while (generation != sniffiesInboxGeneration && signedInAnywhere)
        } finally {
            loadingChats = false
        }
    }

    private suspend fun loadChats(generation: Long) {
        val all = ArrayList<Conversation>()
        val warnings = ArrayList<String>()
        val fetchedAccounts = mutableMapOf<Source, String>()
        val inboxSniffies = activeSniffies
        if (inboxSniffies.signedIn) {
            val account = regularInboxAccount(Source.sniffies)
            try {
                all += inboxSniffies.conversations()
                if (account != null && regularInboxAccount(Source.sniffies) == account) fetchedAccounts[Source.sniffies] = account
            } catch (e: Exception) {
                if (generation != sniffiesInboxGeneration) return
                warnings += "Sniffies: ${e.message}"
                noteAuthFailure(e, Source.sniffies)
            }
        }
        if (generation != sniffiesInboxGeneration) return
        if (grindr.signedIn) {
            val account = regularInboxAccount(Source.grindr)
            try {
                all += grindr.conversations()
                if (account != null && regularInboxAccount(Source.grindr) == account) fetchedAccounts[Source.grindr] = account
            } catch (e: Exception) {
                warnings += "Grindr: ${e.message}"
                noteAuthFailure(e, Source.grindr)
            }
        }
        if (generation != sniffiesInboxGeneration) return
        fetchedInboxAccounts = fetchedAccounts
        all.sortByDescending { it.lastAt ?: Long.MIN_VALUE }
        conversations = all
        chatWarnings = warnings
        regrindViews()
        notifyNewMessages(all, generation)
        checkAway(all, generation)
        if (generation != sniffiesInboxGeneration) return
        WidgetSync.handle(appContext, this, all)
    }

    // MARK: Places and community

    fun refreshPlaces() {
        scope.launch { refreshPlacesSuspend() }
    }

    suspend fun refreshPlacesSuspend() {
        if (!activeSniffies.signedIn) {
            places = emptyList()
            placeWarnings = emptyList()
            return
        }
        if (loadingPlaces) return
        loadingPlaces = true
        try {
            places = activeSniffies.places(gridPoint())
            placeWarnings = emptyList()
        } catch (e: Exception) {
            placeWarnings = listOf("Sniffies: ${e.message}")
            noteAuthFailure(e, Source.sniffies)
        } finally {
            loadingPlaces = false
        }
    }

    fun refreshCommunity() {
        scope.launch { refreshCommunitySuspend() }
    }

    suspend fun refreshCommunitySuspend() {
        val generation = sniffiesInboxGeneration
        val client = activeSniffies
        if (!client.signedIn) {
            communityPosts = emptyList()
            communityWarnings = emptyList()
            return
        }
        if (loadingCommunity) return
        loadingCommunity = true
        try {
            val fetched = client.community()
            if (generation != sniffiesInboxGeneration) return
            // Keep the last two hours of posts we already showed too.
            val cutoff = System.currentTimeMillis() - 2 * 60 * 60 * 1000
            val byId = LinkedHashMap<String, CommunityPost>()
            for (post in communityPosts) if ((post.at ?: Long.MIN_VALUE) >= cutoff) byId[post.id] = post
            for (post in fetched) byId[post.id] = post
            communityPosts = byId.values.sortedBy { it.at ?: Long.MIN_VALUE }
            communityWarnings = emptyList()
        } catch (e: Exception) {
            if (generation != sniffiesInboxGeneration) return
            communityWarnings = listOf("Sniffies: ${e.message}")
            noteAuthFailure(e, Source.sniffies)
        } finally {
            loadingCommunity = false
        }
    }

    suspend fun sendCommunity(text: String, generation: Long) {
        sniffiesFor(generation).sendCommunity(text)
        if (generation == sniffiesInboxGeneration) refreshCommunitySuspend()
    }

    suspend fun place(id: String): PlaceDetail = activeSniffies.place(id)

    suspend fun sendPlaceMessage(placeId: String, text: String): PlaceDetail {
        val fresh = activeSniffies.sendPlaceMessage(placeId, text)
        refreshPlaces()
        return fresh
    }

    // MARK: Views (Viewed Me)

    /** Refresh button in the views screen. */
    fun refreshViews() {
        scope.launch { refreshGrindrViews(force = true) }
    }

    /** Load Grindr's Recent Views list. Cached for 30 seconds unless forced. */
    suspend fun refreshGrindrViews(force: Boolean = false) {
        if (!grindr.signedIn) {
            rawViews = null
            grindrViews = null
            viewsWarning = null
            viewsFetchedAt = 0L
            return
        }
        if (!force && rawViews != null && System.currentTimeMillis() - viewsFetchedAt < 30_000) {
            regrindViews()
            return
        }
        if (loadingViews) {
            for (i in 0 until 40) {
                if (!loadingViews) break
                delay(150)
            }
            regrindViews()
            return
        }
        loadingViews = true
        try {
            rawViews = grindr.views()
            viewsFetchedAt = System.currentTimeMillis()
            viewsWarning = null
            regrindViews()
        } catch (e: Exception) {
            viewsWarning = e.message ?: "Could not load recent views."
            noteAuthFailure(e, Source.grindr)
        } finally {
            loadingViews = false
            WidgetSync.sync(appContext, this)
        }
    }

    /** Re-run matching when the grid or chats change. */
    private fun regrindViews() {
        val raw = rawViews ?: return
        grindrViews = matchedViews(raw)
    }

    /** Match locked viewers to Grindr profiles already loaded in the grid or chats. */
    private fun matchedViews(views: GrindrViews): GrindrViews {
        if (views.locked.isEmpty()) return views
        val byHash = HashMap<String, Card>()
        val byId = HashMap<String, Card>()
        val chatCards = conversations.filter { it.source == Source.grindr }.map { cardFor(it) }
        val known = cards.filter { it.source == Source.grindr } + chatCards
        for (card in known) {
            byId[card.id] = card
            for (url in card.photo) {
                val hash = url.substringAfterLast('/')
                if (hash.isNotEmpty() && !byHash.containsKey(hash)) byHash[hash] = card
            }
        }
        if (byHash.isEmpty() && byId.isEmpty()) return views
        val unlocked = views.unlocked.toMutableList()
        val stillLocked = ArrayList<ViewCard>()
        for (viewer in views.locked) {
            val card = (viewer.photoHash?.let { byHash[it] })
                ?: if (viewer.id.startsWith("g:")) byId[viewer.id] else null
            if (card == null) {
                stillLocked.add(viewer)
                continue
            }
            unlocked.add(
                ViewCard(
                    id = card.id,
                    locked = false,
                    name = card.name,
                    photo = if (viewer.photo.isEmpty()) card.photo else viewer.photo,
                    distanceMiles = card.distanceMiles ?: viewer.distanceMiles,
                    online = card.online,
                    viewedAt = viewer.viewedAt,
                    viewedCount = viewer.viewedCount,
                    secret = viewer.secret,
                    age = card.age,
                    photoHash = viewer.photoHash,
                    matched = true,
                ),
            )
        }
        return GrindrViews(views.total, unlocked, stillLocked)
    }

    // MARK: Away messages

    private fun armAway() {
        prefs.edit()
            .putString("awayStart", (System.currentTimeMillis() / 1000.0).toString())
            .remove("awayHandled")
            .remove("awayStamps")
            .apply()
    }

    private fun disarmAway() {
        prefs.edit().remove("awayStart").remove("awayHandled").remove("awayStamps").apply()
    }

    private fun awaySettings(enabledOnly: Boolean = true): AwaySettings? {
        if (enabledOnly && !awayEnabled) return null
        val key = awayKey.trim()
        if (key.isEmpty()) return null
        return AwaySettings(
            key = key,
            provider = awayProvider,
            model = awayModel.trim(),
            customBase = awayBase.trim(),
            prompt = awayPrompt.trim(),
        )
    }

    private fun awayStart(): Long? {
        if (awaySettings() == null) return null
        val raw = prefs.getString("awayStart", null) ?: run {
            // First check after turning away mode on: start now, never answer old mail.
            prefs.edit()
                .putString("awayStart", (System.currentTimeMillis() / 1000.0).toString())
                .remove("awayHandled")
                .remove("awayStamps")
                .apply()
            return null
        }
        return (raw.toDoubleOrNull() ?: return null).let { (it * 1000).toLong() }
    }

    suspend fun testAway() {
        val settings = awaySettings(enabledOnly = false)
        if (settings == null) {
            notice = "Add your AI API key first."
            return
        }
        try {
            val reply = AwayAI.reply(listOf(AwayTurn("user", "Hello")), settings)
            notice = "AI reply works: $reply"
        } catch (e: Exception) {
            notice = "AI reply failed: ${e.message}"
        }
    }

    // MARK: Individual AI toggle

    /** True when this chat's own AI switch is on. The individual master
     *  switch only shows the per-chat switches; this remembers each one. */
    fun isIndividualAI(conversationId: String?): Boolean {
        if (conversationId == null) return false
        return individualChats.contains(conversationId)
    }

    /** Turn the per-chat AI switch on or off for one conversation. */
    fun toggleIndividualAI(conversationId: String) {
        val on = individualChats.toMutableSet()
        val starts = loadMap("individualAIStart")
        val handled = loadMap("awayHandled")
        if (on.contains(conversationId)) {
            on.remove(conversationId)
            starts.remove(conversationId)
        } else {
            on.add(conversationId)
            // Start from now: do not answer old mail in this chat.
            starts[conversationId] = (System.currentTimeMillis() / 1000.0).toString()
            handled.remove(conversationId)
        }
        individualChats = on
        prefs.edit().putStringSet("individualAIOn", HashSet(on)).apply()
        saveMap("individualAIStart", starts)
        saveMap("awayHandled", handled)
    }

    /** Restart the clock for every per-chat AI switch when the individual
     *  master switch is turned on. Old messages stay unanswered. */
    fun rearmIndividualAI() {
        val now = (System.currentTimeMillis() / 1000.0).toString()
        val starts = loadMap("individualAIStart")
        val handled = loadMap("awayHandled")
        for (id in individualChats) {
            starts[id] = now
            handled.remove(id)
        }
        saveMap("individualAIStart", starts)
        saveMap("awayHandled", handled)
    }

    private fun individualAwayStart(conversationId: String): Long? {
        if (!individualAIEnabled || !isIndividualAI(conversationId)) return null
        val raw = loadMap("individualAIStart")[conversationId] ?: run {
            // No timestamp: start now, never answer old mail.
            val starts = loadMap("individualAIStart")
            starts[conversationId] = (System.currentTimeMillis() / 1000.0).toString()
            saveMap("individualAIStart", starts)
            return null
        }
        return (raw.toDoubleOrNull() ?: return null).let { (it * 1000).toLong() }
    }

    private val individualAIOn: Boolean
        get() = individualAIEnabled && awaySettings(enabledOnly = false) != null

    private fun stamp(convo: Conversation): String =
        "${convo.lastAt ?: 0}|${convo.preview}|${convo.unread}|${convo.mine}"

    /** Check the inbox for new incoming messages and let the AI answer them. */
    private suspend fun checkAway(list: List<Conversation>, generation: Long) {
        val globalOn = awaySettings() != null
        val individualOn = individualAIOn
        if (!globalOn && !individualOn) return
        if (globalOn && awayStart() == null) return
        val stamps = loadMap("awayStamps")
        var changed = false
        for (convo in list) {
            if (generation != sniffiesInboxGeneration) return
            val convoId = convo.conversationId
            val individual = individualOn && isIndividualAI(convoId)
            if (!individual && !globalOn) continue
            val st = stamp(convo)
            if (stamps[convoId] == st) continue
            stamps[convoId] = st
            changed = true
            if (convo.mine) continue
            val target = chatTargetFor(convo)
            try {
                val thread = thread(target)
                if (generation != sniffiesInboxGeneration) return
                awayReply(convoId, target, thread.messages, generation)
            } catch (e: Exception) {
                stamps.remove(convoId)
                changed = true
            }
        }
        if (changed && generation == sniffiesInboxGeneration) saveMap("awayStamps", stamps)
    }

    /** Called by an open chat too, so a reply goes out without waiting for the inbox poll. */
    suspend fun awayRespond(target: ChatTarget, messages: List<Message>) {
        if (!isCurrentChat(target)) return
        val convoId = target.conversationId ?: return
        val individual = individualAIOn && isIndividualAI(convoId)
        if (!individual && awaySettings() == null) return
        awayReply(convoId, target, messages)
    }

    private suspend fun awayReply(conversationId: String, target: ChatTarget, messages: List<Message>, inboxGeneration: Long? = null) {
        val individual = individualAIOn && isIndividualAI(conversationId)
        val settings: AwaySettings?
        val start: Long?
        if (individual) {
            // Per-chat AI works even when Away messages is off. It uses the
            // same provider, key, model and custom prompt.
            settings = awaySettings(enabledOnly = false)
            start = individualAwayStart(conversationId)
        } else {
            settings = awaySettings()
            start = awayStart()
        }
        if (settings == null || start == null) return
        if (awayInFlight.contains(conversationId)) return
        val lastIncoming = messages.lastOrNull { !it.mine } ?: return
        if (lastIncoming.at != null && lastIncoming.at < start) return
        val handled = loadMap("awayHandled")
        if (handled[conversationId] == lastIncoming.id) return
        val turns = AwayAI.turns(messages)
        if (turns.isEmpty()) return
        awayInFlight.add(conversationId)
        try {
            val reply = AwayAI.reply(turns, settings)
            if (!isCurrentChat(target) || inboxGeneration != null && inboxGeneration != sniffiesInboxGeneration) return
            send(target, reply)
            if (!isCurrentChat(target) || inboxGeneration != null && inboxGeneration != sniffiesInboxGeneration) return
            val updated = loadMap("awayHandled")
            updated[conversationId] = lastIncoming.id
            saveMap("awayHandled", updated)
            conversations = conversations.map {
                if (it.conversationId == conversationId) {
                    it.copy(preview = reply, lastAt = System.currentTimeMillis(), mine = true, unread = 0)
                } else it
            }
        } catch (e: Exception) {
            if (!isCurrentChat(target) || inboxGeneration != null && inboxGeneration != sniffiesInboxGeneration) return
            notice = "Away reply failed: ${e.message}"
        } finally {
            awayInFlight.remove(conversationId)
        }
    }

    private fun loadMap(key: String): HashMap<String, String> {
        val out = HashMap<String, String>()
        val raw = prefs.getString(key, null) ?: return out
        try {
            val o = JSONObject(raw)
            for (k in o.keys()) out[k] = o.str(k) ?: ""
        } catch (e: Exception) {
            // Ignore unreadable saved state.
        }
        return out
    }

    private fun saveMap(key: String, map: Map<String, String>) {
        val o = JSONObject()
        for ((k, v) in map) o.put(k, v)
        prefs.edit().putString(key, o.toString()).apply()
    }

    fun chatTargetFor(convo: Conversation): ChatTarget {
        val title = if (convo.name.isEmpty()) (convo.age?.toString() ?: convo.source.label) else convo.name
        return ChatTarget(convo.conversationId, convo.userId, convo.source, title, convo.photo, chatGeneration(convo.source))
    }

    // MARK: Bark alerts

    private fun notifyNewMessages(list: List<Conversation>, generation: Long) {
        val seen = loadMap("barkSeen")
        val seeded = prefs.getBoolean("barkSeeded", false)
        var changed = false
        val fresh = ArrayList<Conversation>()
        for (convo in list) {
            val st = stamp(convo)
            if (seen[convo.conversationId] == st) continue
            if (seeded && !convo.mine && convo.unread > 0) fresh.add(convo)
            seen[convo.conversationId] = st
            changed = true
        }
        if (changed) saveMap("barkSeen", seen)
        if (!seeded) {
            prefs.edit().putBoolean("barkSeeded", true).apply()
            return
        }
        val key = barkKey.trim()
        if (!barkEnabled || key.isEmpty()) return
        for (convo in fresh) {
            val title = if (convo.name.isEmpty()) {
                if (convo.age != null) "${convo.age} · ${convo.source.label}" else convo.source.label
            } else convo.name
            val preview = convo.preview.trim()
            val body = if (barkShowPreview && preview.isNotEmpty()) preview else "New message"
            scope.launch {
                if (generation == sniffiesInboxGeneration) sendBark(key, barkServer, title, body)
            }
        }
    }

    suspend fun testBark() {
        val key = barkKey.trim()
        if (key.isEmpty()) {
            notice = "Enter your Bark push key first."
            return
        }
        val result = sendBark(key, barkServer, "fagbook", "Message alerts are working.")
        notice = result.second
    }

    /** Bark push API v2: POST <server>/push with a JSON body. */
    private suspend fun sendBark(key: String, server: String, title: String, body: String): Pair<Boolean, String> {
        val input = key.trim()
        if (input.isEmpty()) return false to "Enter your Bark push key first."
        var base = "https://api.day.app"
        var deviceKey = input
        val parsedInput = runCatching { java.net.URI(input) }.getOrNull()
        if (parsedInput != null && (parsedInput.scheme == "http" || parsedInput.scheme == "https") && !parsedInput.host.isNullOrEmpty()) {
            base = "${parsedInput.scheme}://${parsedInput.host}" + (if (parsedInput.port != -1) ":${parsedInput.port}" else "")
            deviceKey = parsedInput.path?.split("/")?.firstOrNull { it.isNotEmpty() } ?: ""
        } else {
            var candidate = server.trim()
            if (candidate.isEmpty()) candidate = "https://api.day.app"
            if (!candidate.contains("://")) candidate = "https://$candidate"
            val u = runCatching { java.net.URI(candidate) }.getOrNull()
            if (u == null || (u.scheme != "http" && u.scheme != "https") || u.host.isNullOrEmpty()) {
                return false to "Enter a valid Bark server URL, such as https://api.day.app."
            }
            val port = if (u.port != -1) ":${u.port}" else ""
            val path = (u.path ?: "").trimEnd('/')
            base = "${u.scheme}://${u.host}$port$path"
        }
        if (deviceKey.isEmpty()) return false to "Paste the Bark push key or the example URL from the Bark home screen."
        if (deviceKey.length >= 32 && deviceKey.all { it.isDigit() || it in 'a'..'f' || it in 'A'..'F' }) {
            return false to "That looks like the Device Token from Bark settings. Use the push key or example URL from the Bark home screen instead."
        }
        val encodedKey = java.net.URLEncoder.encode(deviceKey, "UTF-8").replace("+", "%20")
        val payload = JSONObject()
            .put("title", title)
            .put("body", body)
            .put("group", "fagbook")
        return try {
            val result = HTTP.send(
                "POST", base.trimEnd('/') + "/" + encodedKey,
                listOf("Content-Type" to "application/json; charset=utf-8"),
                payload.toString().toByteArray(Charsets.UTF_8), "Bark",
            )
            val json = result.json()
            val code = json?.optInt("code", -1)?.takeIf { it != -1 }
            if (result.status == 200 && (code == null || code == 200)) {
                true to "Sent a test alert to Bark."
            } else {
                val message = (json?.str("message") ?: "").trim()
                if (message.contains("device token from database") || result.status == 404) {
                    false to "Bark did not recognize this push key. Copy the push key or example URL from the Bark home screen. Do not use the Device Token from Bark settings."
                } else if (message.isNotEmpty()) {
                    false to "Bark error: $message"
                } else {
                    false to "Could not send the Bark alert (HTTP ${result.status}). Check the push key and server."
                }
            }
        } catch (e: Exception) {
            false to "Could not reach the Bark server: ${e.message}"
        }
    }

    // MARK: Cards, profiles and chat

    fun cardFor(convo: Conversation): Card = Card(
        id = convo.userId, source = convo.source, name = convo.name, age = convo.age,
        distanceMiles = null, online = convo.online, photo = convo.photo, blurb = "",
        conversationId = convo.conversationId, unread = convo.unread,
    )

    /** A card for an open chat header, so tapping it opens that profile. */
    fun cardFor(target: ChatTarget): Card {
        val convo = conversations.firstOrNull {
            it.source == target.source && (it.conversationId == target.conversationId || it.userId == target.userId)
        }
        val name = if (target.title == target.source.label) "" else target.title
        return Card(
            id = target.userId, source = target.source, name = name, age = convo?.age,
            distanceMiles = null, online = convo?.online ?: false, photo = target.photo, blurb = "",
            conversationId = target.conversationId, unread = 0,
        )
    }

    fun onlineFor(target: ChatTarget): Boolean = conversations.firstOrNull {
        it.source == target.source && (it.conversationId == target.conversationId || it.userId == target.userId)
    }?.online ?: false

    fun cardFor(post: CommunityPost): Card = Card(
        id = post.author, source = Source.sniffies, name = "", age = post.age,
        distanceMiles = null, online = post.online, photo = post.photo, blurb = "",
        conversationId = conversations.firstOrNull { it.source == Source.sniffies && it.userId == post.author }?.conversationId,
        unread = 0,
    )

    /** Build a card from a Sniffies user id (for example from a pasted link). */
    fun cardForSniffiesId(id: String): Card {
        communityPosts.lastOrNull { it.author == id }?.let { return cardFor(it) }
        conversations.firstOrNull { it.source == Source.sniffies && it.userId == id }?.let { return cardFor(it) }
        cards.firstOrNull { it.source == Source.sniffies && it.id == id }?.let { return it }
        harem.firstOrNull { it.source == Source.sniffies && it.userId == id }?.let { saved ->
            return Card(
                id = saved.userId, source = Source.sniffies, name = saved.name, age = saved.age,
                distanceMiles = saved.distanceMiles, online = saved.online, photo = emptyList(), blurb = saved.blurb,
                conversationId = conversations.firstOrNull { it.source == Source.sniffies && it.userId == id }?.conversationId,
                unread = 0,
            )
        }
        return Card(
            id = id, source = Source.sniffies, name = "", age = null, distanceMiles = null, online = false,
            photo = emptyList(), blurb = "",
            conversationId = conversations.firstOrNull { it.source == Source.sniffies && it.userId == id }?.conversationId,
            unread = 0,
        )
    }

    suspend fun profile(card: Card): Profile {
        return when (card.source) {
            Source.sniffies -> activeSniffies.profile(card.id, card.distanceMiles)
            Source.grindr -> {
                val p = grindr.profile(card.id, card)
                val pid = card.id.removePrefix("g:")
                if (pid.isNotEmpty() && pid.all { it in '0'..'9' }) grindr.recordView(pid)
                p
            }
        }
    }

    /** An existing chat with this person, so a profile can open it. */
    fun chatTargetFor(card: Card, profile: Profile?): ChatTarget {
        val convoId = profile?.conversationId ?: card.conversationId
            ?: conversations.firstOrNull { it.source == card.source && it.userId == card.id }?.conversationId
        val title = if (card.name.isEmpty()) (card.age?.toString() ?: card.source.label) else card.name
        return ChatTarget(convoId, card.id, card.source, title, card.photo, chatGeneration(card.source))
    }

    private fun chatGeneration(source: Source): Long? = sniffiesInboxGeneration.takeIf { source == Source.sniffies }

    fun isCurrentChat(target: ChatTarget): Boolean =
        target.source != Source.sniffies || target.sniffiesGeneration == sniffiesInboxGeneration

    private fun sniffiesFor(generation: Long?): SniffiesClient {
        if (generation != sniffiesInboxGeneration) throw ApiError(409, "Sniffies session changed. Reopen this view.")
        return activeSniffies
    }

    suspend fun thread(target: ChatTarget): Thread {
        if (target.source == Source.sniffies) sniffiesFor(target.sniffiesGeneration)
        val convoId = target.conversationId ?: return Thread(emptyList(), null)
        return when (target.source) {
            Source.sniffies -> sniffiesFor(target.sniffiesGeneration).thread(convoId).also { sniffiesFor(target.sniffiesGeneration) }
            Source.grindr -> grindr.thread(convoId)
        }
    }

    suspend fun send(target: ChatTarget, text: String): String? = when (target.source) {
        Source.sniffies -> sniffiesFor(target.sniffiesGeneration).send(target.conversationId, target.userId, text)
        Source.grindr -> grindr.send(target.conversationId, target.userId, text)
    }

    suspend fun sendPhoto(context: Context, uri: android.net.Uri, target: ChatTarget): String? {
        val jpeg = ImagePrep.jpeg(context, uri)
        return when (target.source) {
            Source.sniffies -> sniffiesFor(target.sniffiesGeneration).sendPhoto(target.conversationId, target.userId, jpeg)
            Source.grindr -> grindr.sendPhoto(target.conversationId, target.userId, jpeg)
        }
    }

    suspend fun sendPhotoBytes(data: ByteArray, target: ChatTarget): String? {
        val jpeg = ImagePrep.jpeg(data)
        return when (target.source) {
            Source.sniffies -> sniffiesFor(target.sniffiesGeneration).sendPhoto(target.conversationId, target.userId, jpeg)
            Source.grindr -> grindr.sendPhoto(target.conversationId, target.userId, jpeg)
        }
    }

    suspend fun markRead(target: ChatTarget, incoming: Message) {
        val convoId = target.conversationId ?: return
        when (target.source) {
            Source.sniffies -> {
                if (!isCurrentChat(target)) return
                sniffiesFor(target.sniffiesGeneration).markRead(convoId, target.userId, incoming.id)
            }
            Source.grindr -> grindr.markRead(convoId, incoming.id)
        }
        if (!isCurrentChat(target)) return
        conversations = conversations.map { if (it.source == target.source && it.conversationId == convoId) it.copy(unread = 0) else it }
    }

    suspend fun block(card: Card) {
        when (card.source) {
            Source.sniffies -> activeSniffies.block(card.id)
            Source.grindr -> grindr.block(card.id)
        }
        cards = cards.filter { it.id != card.id }
    }

    // MARK: Photo drawer

    suspend fun drawerPhotos(): List<DrawerPhoto> {
        val generation = sniffiesInboxGeneration
        val client = activeSniffies
        val all = ArrayList<DrawerPhoto>()
        if (client.signedIn) {
            try { all += client.savedChatPhotos().map { it.copy(sniffiesGeneration = generation) } } catch (e: Exception) { /* best effort */ }
        }
        if (grindr.signedIn) {
            try { all += grindr.drawerPhotos() } catch (e: Exception) { /* best effort */ }
        }
        return if (generation == sniffiesInboxGeneration) all else all.filter { it.source != Source.sniffies }
    }

    suspend fun sendDrawerPhoto(photo: DrawerPhoto, target: ChatTarget): String? {
        if (photo.source == Source.sniffies) sniffiesFor(photo.sniffiesGeneration)
        if (target.source == Source.sniffies && photo.sniffiesFile != null) {
            return sniffiesFor(target.sniffiesGeneration).sendSavedPhoto(target.conversationId, target.userId, photo.sniffiesFile)
        }
        if (target.source == Source.grindr && photo.grindrMediaId != null) {
            return grindr.sendDrawerPhoto(target.conversationId, target.userId, photo.grindrMediaId)
        }
        val url = photo.urls.firstOrNull() ?: throw ApiError(400, "That photo is unavailable.")
        val data = fetchPhotoData(url)
        if (photo.source == Source.sniffies) sniffiesFor(photo.sniffiesGeneration)
        return sendPhotoBytes(data, target)
    }

    suspend fun sendCommunityPhoto(context: Context, uri: android.net.Uri, caption: String, generation: Long) {
        val jpeg = ImagePrep.jpeg(context, uri)
        sniffiesFor(generation).sendCommunityPhoto(jpeg, caption)
        if (generation == sniffiesInboxGeneration) refreshCommunitySuspend()
    }

    suspend fun sendDrawerPhotoToCommunity(photo: DrawerPhoto, caption: String, generation: Long) {
        if (photo.source == Source.sniffies) sniffiesFor(photo.sniffiesGeneration)
        if (photo.sniffiesFile != null) {
            sniffiesFor(generation).sendSavedCommunityPhoto(photo.sniffiesFile, caption)
        } else {
            val url = photo.urls.firstOrNull() ?: throw ApiError(400, "That photo is unavailable.")
            val data = fetchPhotoData(url)
            sniffiesFor(generation).sendCommunityPhoto(ImagePrep.jpeg(data), caption)
        }
        if (generation == sniffiesInboxGeneration) refreshCommunitySuspend()
    }

    // MARK: Place AI

    suspend fun askAboutPlace(detail: PlaceDetail, place: Place, question: String, history: List<AwayTurn>): String {
        val base = awaySettings(enabledOnly = false)
            ?: throw ApiError(400, "Add your AI API key in Accounts to ask about places.")
        val system = """
            You are a helpful local guide inside a dating app. Answer only from the venue details below. Be concise and friendly. Do not invent facts. If the details do not answer a question, say so.

            Venue details:
            ${placeContext(detail, place)}
        """.trimIndent()
        val settings = AwaySettings(base.key, base.provider, base.model, base.customBase, system)
        val trimmed = question.trim()
        val turns = ArrayList(history)
        turns.add(AwayTurn("user", if (trimmed.isEmpty()) "Summarize this venue." else trimmed))
        return AwayAI.reply(turns, settings, maxTokens = 700)
    }

    private fun placeContext(detail: PlaceDetail, place: Place): String {
        val lines = ArrayList<String>()
        lines.add("Name: " + (if (detail.name.isEmpty()) place.name else detail.name))
        val type = if (detail.type.isEmpty()) place.type else detail.type
        if (type.isNotEmpty()) lines.add("Type: $type")
        if (detail.address.isNotEmpty()) lines.add("Address: ${detail.address}")
        Units.miles(place.distanceMiles)?.let { lines.add("Distance from you: $it") }
        if (detail.description.isNotEmpty()) lines.add("Description: ${detail.description}")
        if (detail.summary.isNotEmpty()) lines.add("Summary: ${detail.summary}")
        if (detail.campus) lines.add("Campus venue: yes")
        if (detail.darkroom) lines.add("Has a darkroom: yes")
        if (detail.visitors > 0) lines.add("People checked in now: ${detail.visitors}")
        if (detail.visits > 0) lines.add("Recorded visits: ${detail.visits}")
        val recent = detail.messages.filter { !it.deleted && it.body.isNotEmpty() }.takeLast(8)
        if (recent.isNotEmpty()) {
            lines.add("Recent place chat:")
            for (post in recent) lines.add("- ${post.body}")
        }
        return lines.joinToString("\n")
    }

    // MARK: Harem

    private val haremDir: File get() = File(appContext.filesDir, "Harem").apply { mkdirs() }
    private val haremIndex: File get() = File(haremDir, "harem.json")

    fun haremPhotoPath(name: String): String = File(haremDir, name).absolutePath

    private fun loadHarem() {
        val text = try { haremIndex.readText() } catch (e: Exception) { return }
        harem = parseHarem(text)
    }

    private fun parseHarem(text: String): List<HaremProfile> {
        return try {
            val arr = JSONArray(text)
            val out = ArrayList<HaremProfile>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val source = Source.entries.firstOrNull { it.name == o.str("source") } ?: continue
                val statsArr = o.optJSONArray("stats")
                val stats = ArrayList<StatRow>()
                if (statsArr != null) {
                    for (j in 0 until statsArr.length()) {
                        val s = statsArr.optJSONObject(j) ?: continue
                        stats.add(StatRow(s.str("label") ?: "", s.str("value") ?: ""))
                    }
                }
                val photosArr = o.optJSONArray("photos")
                val photos = ArrayList<String>()
                if (photosArr != null) {
                    for (j in 0 until photosArr.length()) photosArr.optString(j).takeIf { it.isNotEmpty() }?.let { photos.add(it) }
                }
                out.add(
                    HaremProfile(
                        userId = o.str("userId") ?: "",
                        source = source,
                        name = o.str("name") ?: "",
                        age = JSONValue.age(o.raw("age")),
                        distanceMiles = JSONValue.number(o.raw("distanceMiles")),
                        online = o.optBoolean("online", false),
                        blurb = o.str("blurb") ?: "",
                        stats = stats,
                        photos = photos,
                        savedAt = (JSONValue.number(o.raw("savedAt")) ?: 0.0).toLong(),
                    ),
                )
            }
            out
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun saveHarem() {
        val arr = JSONArray()
        for (item in harem) {
            val o = JSONObject()
                .put("userId", item.userId)
                .put("source", item.source.name)
                .put("name", item.name)
                .put("age", item.age ?: JSONObject.NULL)
                .put("distanceMiles", item.distanceMiles ?: JSONObject.NULL)
                .put("online", item.online)
                .put("blurb", item.blurb)
                .put("savedAt", item.savedAt)
            val statsArr = JSONArray()
            for (s in item.stats) statsArr.put(JSONObject().put("label", s.label).put("value", s.value))
            o.put("stats", statsArr)
            val photosArr = JSONArray()
            for (p in item.photos) photosArr.put(p)
            o.put("photos", photosArr)
            arr.put(o)
        }
        try {
            haremIndex.writeText(arr.toString())
        } catch (e: Exception) {
            // Ignore disk write errors.
        }
    }

    fun isHared(card: Card): Boolean = harem.any { it.userId == card.id && it.source == card.source }

    fun isHared(userId: String, source: Source): Boolean = harem.any { it.userId == userId && it.source == source }

    /** Heart or un-heart a profile. Hearting saves a local copy of the photo and profile details. */
    suspend fun toggleHarem(card: Card, profile: Profile?) {
        val existing = harem.firstOrNull { it.userId == card.id && it.source == card.source }
        if (existing != null) {
            harem = harem.filter { it.id != existing.id }
            deleteHaremPhotos(existing)
            saveHarem()
            return
        }
        var detail = profile
        if (detail == null) {
            try { detail = profile(card) } catch (e: Exception) { /* keep card data */ }
        }
        val groups: List<List<String>> = if (!detail?.photos.isNullOrEmpty()) {
            detail!!.photos
        } else {
            if (card.photo.isEmpty()) emptyList() else listOf(card.photo)
        }
        val safeId = card.id.filter { it.isLetterOrDigit() }
        val files = ArrayList<String>()
        for ((index, group) in groups.take(8).withIndex()) {
            for (url in group) {
                val data = try { fetchPhotoData(url) } catch (e: Exception) { null }
                if (data == null || data.isEmpty()) continue
                val name = "${card.source.name}-$safeId-$index.jpg"
                val file = File(haremDir, name)
                if (runCatching { file.writeBytes(data) }.isSuccess) {
                    files.add(name)
                    break
                }
            }
        }
        val item = HaremProfile(
            userId = card.id,
            source = card.source,
            name = (detail?.name ?: card.name).trim(),
            age = detail?.age ?: card.age,
            distanceMiles = detail?.distanceMiles ?: card.distanceMiles,
            online = detail?.online ?: card.online,
            blurb = detail?.blurb ?: card.blurb,
            stats = detail?.stats ?: emptyList(),
            photos = files,
            savedAt = System.currentTimeMillis(),
        )
        harem = listOf(item) + harem
        saveHarem()
    }

    fun removeHared(item: HaremProfile) {
        harem = harem.filter { it.id != item.id }
        deleteHaremPhotos(item)
        saveHarem()
    }

    private fun deleteHaremPhotos(item: HaremProfile) {
        for (name in item.photos) runCatching { File(haremDir, name).delete() }
    }

    /** Download a photo with a simple user agent. */
    suspend fun fetchPhotoData(url: String): ByteArray {
        val (status, bytes) = HTTP.getBytes(url, listOf("User-Agent" to "fagbook/1.0", "Accept" to "image/*,*/*"), "photo")
        if (status !in 200..299 || bytes.isEmpty()) throw ApiError(502, "Could not load that photo.")
        return bytes
    }
}
