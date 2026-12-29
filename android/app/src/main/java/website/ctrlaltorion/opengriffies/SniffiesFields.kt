package website.ctrlaltorion.opengriffies

import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** The editable Sniffies profile fields, ported from the iOS app's SniffiesFields.swift. */
data class SniffiesField(
    val key: String,
    val label: String,
    val section: String,
    val kind: Kind,
) {
    sealed class Kind {
        data class Number(val min: Int, val max: Int) : Kind()
        data class One(val options: List<String>) : Kind()
        data class Many(val options: List<String>, val max: Int?) : Kind()
        object DateField : Kind()
        data class Endowment(val min: Int, val max: Int) : Kind()
    }

    companion object {
        val guyTypes = listOf(
            "bear", "biker", "bro", "clean-cut", "corporate", "curious", "daddy", "discreet",
            "femme", "ftm", "gaymer", "geek", "goth", "guy-nextdoor", "jock", "leather", "masc",
            "mtf", "nudist", "otter", "poz", "punk", "pup", "rugged", "skater", "son", "sporty",
            "surfer", "swinger", "trans", "trendy", "trucker", "twink", "poz-undetectable",
        )

        val all: List<SniffiesField> = listOf(
            SniffiesField("stats.age", "Age", "Stats", Kind.Number(18, 99)),
            SniffiesField("stats.heightInCm", "Height", "Stats", Kind.Number(120, 230)),
            SniffiesField("stats.weightInKg", "Weight", "Stats", Kind.Number(35, 250)),
            SniffiesField("stats.body", "Body", "Stats", Kind.One(listOf("slim", "athletic", "muscular", "average", "stocky", "chubby", "large"))),
            SniffiesField("stats.endowment", "Endowment", "Stats", Kind.Endowment(5, 35)),
            SniffiesField("sexuality.gender", "Gender", "Sexuality", Kind.One(listOf("man", "woman", "nonbinary"))),
            SniffiesField("sexuality.spectrum", "Orientation", "Sexuality", Kind.One(listOf("straight", "straight-curious", "bicurious", "bi", "gay"))),
            SniffiesField("sexuality.attitude", "Position", "Sexuality", Kind.One(listOf("side", "bottom-sub", "bottom", "bottom-power", "vers-bottom", "vers", "vers-top", "top-sub", "top", "top-dom"))),
            SniffiesField("sexuality.expression", "I am", "Sexuality", Kind.Many(guyTypes, 2)),
            SniffiesField("scene.attraction", "Into", "Scene", Kind.Many(guyTypes, 3)),
            SniffiesField("scene.hosting", "Hosting", "Scene", Kind.Many(listOf("host", "travel"), null)),
            SniffiesField("scene.public", "Public places", "Scene", Kind.Many(listOf("arcade", "bar", "bathhouse", "beach", "car", "event", "gym", "outdoor", "park", "restroom", "sauna", "truckstop"), null)),
            SniffiesField("scene.action", "Action", "Scene", Kind.Many(listOf("ball-play", "cuddle", "fingering", "fisting", "frotting", "fucking", "jerk-off", "rimming", "massage", "makeout", "oral", "oral-giving", "oral-receiving", "oral-swallow"), 3)),
            SniffiesField("scene.interaction", "Interaction", "Scene", Kind.Many(listOf("anonymous", "blindfolded", "bukkake", "cum-and-go", "dirty-talk", "door-open", "drop-pants", "edging", "eye-contact", "flip", "gloryhole", "gooning", "no-recip", "mild-to-wild", "mutual", "pump-and-dump", "rough", "understall", "vanilla", "watch-only", "worship"), 3)),
            SniffiesField("scene.fetishes", "Fetishes", "Scene", Kind.Many(listOf("body-armpits", "body-ass", "body-body-hair", "body-bulges", "body-cocks-hard", "body-cocks-soft", "body-cocks-hung", "body-cum", "body-facial-hair", "body-feet", "body-hands", "body-happy-trail", "body-long-hair", "body-muscles", "body-musk", "body-nipples", "body-pecs", "body-piercings", "body-pubes-natural", "body-pubes-shaved", "body-pubes-trimmed", "body-scars", "body-spit", "body-tatoos", "clothing-baseball-caps", "clothing-boots", "clothing-denim", "clothing-leather", "clothing-lingerie", "clothing-masks", "clothing-onsies", "clothing-rubber", "clothing-sagging", "clothing-singlets", "clothing-sneakers", "clothing-socks", "clothing-spandex-lycra", "clothing-speedos", "clothing-sports-uniforms", "clothing-sports-gear", "clothing-suits", "clothing-uniforms", "clothing-underwear", "clothing-underwear-boxers", "clothing-underwear-boxer-briefs", "clothing-underwear-briefs", "clothing-underwear-jockstraps", "clothing-underwear-mesh", "clothing-underwear-nylons", "clothing-underwear-panties", "clothing-underwear-used", "clothing-underwear-tighty-whities"), 6)),
            SniffiesField("scene.kinks", "Kinks", "Scene", Kind.Many(listOf("BDSM", "bondage", "chastity", "CMNM", "cum-play", "edging", "enimas", "exhibitionism", "facials", "ffm", "fisting", "freeballing", "fleshlights", "gags-tape", "gas-masks", "gloryholes", "groups", "humiliation", "mirror-play", "mmf", "pig-play", "porn", "sex-toys", "sex-dolls", "shaving", "sounding", "spanking", "voyeurism", "watersports", "wedgies", "whipping", "age-play", "classrooms", "costume-play", "cucking", "delivery-guy", "doctor-patient", "first-time", "furry", "handy-man", "public-locker-rooms", "public-nudity", "public-restrooms", "public-showers", "pup-play", "slave-master", "sleep-play", "slumber-party", "superhero"), 6)),
            SniffiesField("health.hivStatus", "HIV status", "Health", Kind.One(listOf("negative", "prep", "positive", "undetectable", "unknown", "private"))),
            SniffiesField("health.hivTestedDate", "Last HIV test", "Health", Kind.DateField),
            SniffiesField("health.stdTestedDate", "Last STI test", "Health", Kind.DateField),
            SniffiesField("health.protection", "Protection", "Health", Kind.One(listOf("bareback", "bareback-prep", "safe", "safer-only", "safe-or-bareback", "lets-talk"))),
            SniffiesField("health.immunizations", "Vaccines and prevention", "Health", Kind.Many(listOf("covid-1", "monkeypox-1", "doxypep", "condoms"), null)),
            SniffiesField("health.drugAbuse", "Substances", "Health", Kind.Many(listOf("alcohol", "cannabis", "tobacco", "poppers", "pnp", "other", "discuss"), null)),
            SniffiesField("health.carrying", "Carrying", "Health", Kind.Many(listOf("condoms", "lube", "naloxone", "drug-test-strips", "discuss"), null)),
        )

        val sections = listOf("Stats", "Sexuality", "Scene", "Health")

        fun optionLabel(value: String): String {
            when (value) {
                "prep" -> return "Negative, on PrEP"
                "covid-1" -> return "COVID-19"
                "monkeypox-1" -> return "Mpox"
                "doxypep" -> return "DoxyPEP"
                "pnp" -> return "PnP"
                "ftm" -> return "FTM"
                "mtf" -> return "MTF"
                "ffm" -> return "FFM"
                "mmf" -> return "MMF"
                "lets-talk" -> return "Let's talk"
            }
            if (value == value.uppercase(Locale.US)) return value
            val words = value.replace("-", " ")
            return words.replaceFirstChar { it.uppercase(Locale.US) }
        }
    }
}

/** One field's value, as the editor holds it. */
sealed class FieldValue {
    data class Num(val value: Int?) : FieldValue()
    data class One(val value: String?) : FieldValue()
    data class Many(val values: List<String>) : FieldValue()
    data class Day(val value: Long?) : FieldValue()
    data class Endowment(val lengthCm: Int?, val isCut: Boolean?) : FieldValue()

    val isSet: Boolean
        get() = when (this) {
            is Num -> value != null
            is One -> value != null
            is Many -> values.isNotEmpty()
            is Day -> value != null
            is Endowment -> lengthCm != null
        }

    val json: Any
        get() = when (this) {
            is Num -> value ?: JSONObject.NULL
            is One -> value ?: JSONObject.NULL
            is Many -> JSONArray(values)
            is Day -> value?.let { dayFormat().format(Date(it)) + "T00:00:00.000Z" } ?: JSONObject.NULL
            is Endowment -> JSONObject()
                .put("lengthInCm", lengthCm ?: JSONObject.NULL)
                .put("isCut", isCut ?: JSONObject.NULL)
        }

    /** Empty value of the same shape, for a field hidden from the public profile. */
    val unsetJson: Any
        get() = when (this) {
            is Many -> JSONArray()
            is Endowment -> JSONObject().put("lengthInCm", JSONObject.NULL).put("isCut", JSONObject.NULL)
            else -> JSONObject.NULL
        }

    companion object {
        private fun dayFormat(): SimpleDateFormat =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }

        fun empty(kind: SniffiesField.Kind): FieldValue = when (kind) {
            is SniffiesField.Kind.Number -> Num(null)
            is SniffiesField.Kind.One -> One(null)
            is SniffiesField.Kind.Many -> Many(emptyList())
            is SniffiesField.Kind.DateField -> Day(null)
            is SniffiesField.Kind.Endowment -> Endowment(null, null)
        }

        /** Read a stored Sniffies value, keeping only what the field allows. */
        fun read(raw: Any?, kind: SniffiesField.Kind): FieldValue {
            return when (kind) {
                is SniffiesField.Kind.Number -> Num(
                    JSONValue.bounded(raw, kind.min.toDouble(), kind.max.toDouble())?.let { Math.round(it).toInt() },
                )
                is SniffiesField.Kind.One -> One((raw as? String)?.takeIf { kind.options.contains(it) })
                is SniffiesField.Kind.Many -> {
                    val list = (raw as? JSONArray)?.let { a -> (0 until a.length()).mapNotNull { a.opt(it) as? String } } ?: emptyList()
                    Many(list.filter { kind.options.contains(it) }.distinct())
                }
                is SniffiesField.Kind.DateField -> {
                    val text = raw as? String
                    if (text == null || text.length < 10) Day(null) else {
                        try {
                            Day(dayFormat().parse(text.substring(0, 10))?.time)
                        } catch (e: Exception) {
                            Day(null)
                        }
                    }
                }
                is SniffiesField.Kind.Endowment -> {
                    val block = raw as? JSONObject
                    Endowment(
                        JSONValue.bounded(block?.opt("lengthInCm"), kind.min.toDouble(), kind.max.toDouble())?.let { Math.round(it).toInt() },
                        block?.opt("isCut") as? Boolean,
                    )
                }
            }
        }
    }
}

data class OwnPhoto(val path: String, val isPrimary: Boolean, val pending: Boolean, val urls: List<String>)

/** Your own Sniffies profile, as the editor loads it. */
data class SniffiesMyProfile(
    val userId: String,
    val aboutMe: String,
    val values: Map<String, FieldValue>,
    val visible: Map<String, Boolean>,
    val photos: List<OwnPhoto>,
)
