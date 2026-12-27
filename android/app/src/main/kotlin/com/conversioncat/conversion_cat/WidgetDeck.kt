package com.conversioncat.conversion_cat

import java.math.BigDecimal
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.roundToLong
import kotlin.math.sign
import org.json.JSONArray
import org.json.JSONObject

/** One way round of a conversion: answer = (amount + pre) * mul / div + post. */
class Side(json: JSONObject) {
    val from: String = json.getString("from")
    val to: String = json.getString("to")
    val amount: String = json.getString("amount")
    private val pre = json.getDouble("pre")
    private val mul = json.getDouble("mul")
    private val div = json.getDouble("div")
    private val post = json.getDouble("post")
    private val style = json.getString("style")
    private val open = json.getString("open")

    fun answer(amount: Double): String = format((amount + pre) * mul / div + post, style)

    /** What the app needs to open this conversion. */
    fun openWith(amount: Double): String = JSONObject(open).put("amount", amount).toString()
}

/** A favorite, worked out in advance by the app. `widget_deck.dart` writes these. */
class Card(json: JSONObject) {
    val title: String = json.getString("title")
    val face: String = json.getString("face")
    val value = json.getDouble("value")
    val plain: String = json.getString("plain")
    val sides = json.getJSONArray("sides").let { listOf(Side(it.getJSONObject(0)), Side(it.getJSONObject(1))) }

    /** Tells this favorite apart from the others, even when their order changes. */
    val id = json.getJSONArray("sides").getJSONObject(0).getString("open")
}

/** Empty when the app hasn't saved anything the widget can read. */
fun readDeck(json: String?): List<Card> =
    try {
        val list = JSONArray(json ?: "[]")
        List(list.length()) { Card(list.getJSONObject(it)) }
    } catch (_: Exception) {
        emptyList()
    }

/** What one widget is showing. [text] is null until something has been typed. */
data class Entry(val card: String = "", val swapped: Boolean = false, val text: String? = null) {
    fun index(deck: List<Card>) = deck.indexOfFirst { it.id == card }.coerceAtLeast(0)

    fun press(key: String, deck: List<Card>): Entry {
        val at = index(deck)
        val now = copy(card = deck[at].id)
        val typed = text ?: ""
        return when (key) {
            "next" -> Entry(deck[(at + 1) % deck.size].id)
            "swap" -> now.copy(swapped = !swapped)
            "clear" -> now.copy(text = "")
            "back" -> now.copy(text = (text ?: deck[at].plain).dropLast(1))
            "." -> if ('.' in typed) now else now.copy(text = typed.ifEmpty { "0" } + ".")
            else -> {
                val longer = (typed + key).trimStart('0').let { if (it.startsWith('.')) "0$it" else it }
                // Typing starts over from the favorite's own amount, like a calculator.
                if (longer.count(Char::isDigit) > MAX_DIGITS) now else now.copy(text = longer.ifEmpty { "0" })
            }
        }
    }

    fun side(card: Card) = card.sides[if (swapped) 1 else 0]

    fun value(card: Card): Double = if (text == null) card.value else text.toDoubleOrNull() ?: 0.0

    /** The amount as typed, with commas. */
    fun shown(card: Card): String {
        if (text == null) return side(card).amount
        val whole = text.substringBefore('.').ifEmpty { "0" }
        return grouped(whole) + text.drop(text.substringBefore('.').length)
    }

    fun encode(): String =
        JSONObject().put("card", card).put("swapped", swapped).put("text", text ?: JSONObject.NULL).toString()

    companion object {
        private const val MAX_DIGITS = 10

        fun decode(json: String?): Entry =
            try {
                val m = JSONObject(json ?: "{}")
                Entry(
                    m.optString("card"),
                    m.optBoolean("swapped"),
                    if (m.isNull("text")) null else m.getString("text"),
                )
            } catch (_: Exception) {
                Entry()
            }
    }
}

// The rest must give the same text as numbers.dart. Tests compare the two.

private fun format(v: Double, style: String): String =
    when (style) {
        "money" -> money(v, false)
        "money0" -> money(v, true)
        "kitchen" -> kitchen(v)
        "round" -> "${(sign(v) * abs(v).roundToLong()).toLong()}"
        else -> number(v, style.drop(1).toInt())
    }

private fun money(v: Double, noCents: Boolean): String =
    when {
        v != 0.0 && v < 1 -> number(v, 4)
        noCents && v >= 100 -> fixed(v, 0, 0)
        else -> fixed(v, 2, 2)
    }

private fun number(v: Double, digits: Int): String {
    if (v == 0.0) return "0"
    if (v >= 1e15 || v < 1e-9) return String.format(Locale.US, "%.3e", v)
    var decimals = 0
    var x = v
    while (x < 10.0.pow(digits - 1) && decimals < 14) {
        x *= 10
        decimals++
    }
    return fixed(v, 0, decimals)
}

private val fractions =
    listOf(
        0.0 to "", 1 / 8.0 to "⅛", 1 / 4.0 to "¼", 1 / 3.0 to "⅓", 3 / 8.0 to "⅜", 1 / 2.0 to "½",
        5 / 8.0 to "⅝", 2 / 3.0 to "⅔", 3 / 4.0 to "¾", 7 / 8.0 to "⅞", 1.0 to "",
    )

private fun kitchen(v: Double): String {
    for ((part, sign) in fractions) {
        if (abs(v - floor(v) - part) < 0.005) {
            val whole = floor(v) + if (part == 1.0) 1 else 0
            if (whole == 0.0 && sign.isEmpty()) break
            return listOf(if (whole > 0) number(whole, 6) else "", sign).filter { it.isNotEmpty() }.joinToString(" ")
        }
    }
    return number(v, if (v < 10) 3 else 4)
}

/** Rounds the way Dart's NumberFormat does: only the part after the point. */
private fun fixed(v: Double, least: Int, most: Int): String {
    var whole = floor(v)
    val scale = 10.0.pow(most)
    var part = ((v - whole) * scale).roundToLong()
    if (part >= scale) {
        whole++
        part -= scale.toLong()
    }
    var decimals = if (most == 0) "" else "$part".padStart(most, '0')
    while (decimals.length > least && decimals.endsWith('0')) decimals = decimals.dropLast(1)
    val text = grouped(BigDecimal(whole).toPlainString())
    return if (decimals.isEmpty()) text else "$text.$decimals"
}

private fun grouped(whole: String) = whole.reversed().chunked(3).joinToString(",").reversed()
