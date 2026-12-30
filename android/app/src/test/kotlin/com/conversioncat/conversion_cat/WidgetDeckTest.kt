package com.conversioncat.conversion_cat

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class WidgetDeckTest {
    /** The file comes from widget_deck_test.dart, so this is what the app itself says. */
    private val cases = JSONObject(javaClass.getResource("/widget_cases.json")!!.readText())
    private val decks =
        cases.getJSONArray("decks").let { all -> List(all.length()) { all.getJSONObject(it) } }
    private val deck = readDeck(decks[0].getString("deck"))!!

    private fun type(keys: List<String>, deck: Deck = this.deck, from: Entry = Entry()) =
        keys.fold(from) { entry, key -> entry.press(key, deck) }

    /** Digits past the 15th are only rounding noise, in the app too. */
    private fun exactPart(answer: String): String {
        var digits = 0
        return answer.map { if (it.isDigit() && ++digits > 15) '0' else it }.joinToString("")
    }

    private fun typed(text: String) = text.map { it.toString() }

    private fun Shown.question() = "$amountText ${from.symbol}"

    private fun Shown.full() = "$answer ${to.symbol}"

    @Test
    fun favoritesMatchTheApp() {
        var checked = 0
        for (case in decks) {
            val deck = readDeck(case.getString("deck"))!!
            val expected = case.getJSONArray("favorites")
            assertEquals(expected.length(), deck.favorites.size)
            deck.favorites.forEachIndexed { at, favorite ->
                for (swapped in listOf(false, true)) {
                    val side = expected.getJSONArray(at).getJSONObject(if (swapped) 1 else 0)
                    val start = Entry(favorite.id, swapped)
                    val s = start.shown(deck)
                    val preset = side.getJSONArray("preset")
                    assertEquals(preset[0], s.question())
                    assertEquals(preset[1], s.full())
                    assertEquals(preset[2].takeIf { it != JSONObject.NULL }, s.each)
                    val answers = side.getJSONObject("typed")
                    for (text in answers.keys()) {
                        val typed = type(typed(text), deck, start).shown(deck)
                        assertEquals(
                            "$text ${s.from.symbol}", exactPart(answers.getString(text)), exactPart(typed.full()),
                        )
                        checked++
                    }
                }
            }
        }
        assertTrue("$checked", checked > 1000)
    }

    @Test
    fun everythingThatCanBePickedMatchesTheApp() {
        val picks = cases.getJSONArray("picks")
        for (i in 0 until picks.length()) {
            val pick = picks.getJSONArray(i)
            val c = JSONObject(pick.getString(0))
            val kind = c.getString("kind")
            // The other sizes of cups are only there for favorites that use them.
            val job =
                if (kind == "baking" || kind == "volume") "$kind-${c.getString("system")}" else kind
            val deck = decks.map { readDeck(it.getString("deck"))!! }.first { d -> d.jobs.any { it.id == job } }
            val thing = if (kind == "metals") "${c.getString("of")}-${c.getInt("karat")}" else c.getString("of")
            val entry = Entry(null, false, job, c.getString("from"), c.getString("to"), thing)
            listOf("1", "12.5", "350").forEachIndexed { at, text ->
                val shown = entry.copy(text = text).shown(deck)
                assertEquals("$text of $c", pick.getString(at + 1), shown.full())
                // And it opens in the app as the same thing.
                val sent = JSONObject(shown.encode())
                assertEquals(text.toDouble(), sent.getDouble("amount"), 0.0)
                for (part in listOf("kind", "from", "to", "of", "karat", "system")) {
                    assertEquals("$part of $c", "${c[part]}", "${sent[part]}")
                }
            }
            assertEquals("$c", if (pick.isNull(4)) null else pick.getString(4), entry.shown(deck).each)
        }
        assertTrue(picks.length() > 500)
    }

    @Test
    fun typing() {
        fun shown(vararg keys: String) = type(keys.toList()).shown(deck).amountText
        assertEquals("100", shown())
        assertEquals("5", shown("5"))
        assertEquals("1,234,567", shown("1", "2", "3", "4", "5", "6", "7"))
        assertEquals("0", shown("0", "00", "0"))
        assertEquals("0.05", shown(".", "0", "5"))
        assertEquals("1.5", shown("1", ".", ".", "5"))
        assertEquals("1,000.", shown("1", "00", "0", "."))
        assertEquals("10", shown("back"))
        assertEquals("0", shown("back", "back", "back", "back"))
        assertEquals("0", shown("7", "clear"))
        assertEquals("8", shown("7", "clear", "8"))
        assertEquals("1,234,567,890", shown(*typed("12345678901").toTypedArray()))
        assertEquals("42", shown("4", "2", "swap"))
        assertEquals("2,400", shown("4", "2", "next"))
        assertEquals("100", shown(*Array(deck.favorites.size) { "next" }))
    }

    @Test
    fun picksAnotherConverter() {
        val menu = Entry().press("jobs", deck)
        val choices = menu.choices(deck)
        assertEquals(
            listOf(
                "Favorites", "Currency", "Ingredients", "Volume", "Oven", "Weight", "Distance", "Metals",
                "Settings", "Back",
            ),
            choices.map { it.label },
        )
        assertEquals(listOf("Favorites"), choices.filter { it.chosen }.map { it.label })
        fun pick(label: String) = menu.press(choices.first { it.label == label }.key, deck)

        val weight = pick("Weight")
        assertEquals("1 kg", weight.shown(deck).question())
        assertEquals("2.20462 lb", weight.shown(deck).full())
        assertEquals("", weight.menu)
        assertNull(weight.at(deck))
        assertEquals("7 kg", weight.press("7", deck).shown(deck).question())
        assertEquals("350 °F", pick("Oven").shown(deck).question())
        assertEquals("100 USD", pick("Currency").shown(deck).question())
        assertEquals("1 oz t", pick("Metals").shown(deck).question())
        // Back to favorites, from the list or with the arrow.
        assertEquals(0, weight.press("jobs", deck).press("=favorites", deck).at(deck))
        assertEquals(0, weight.press("next", deck).at(deck))
        // Pressing the name again closes the list and changes nothing.
        assertEquals(weight, weight.press("jobs", deck).press("close", deck))
        assertEquals(weight, weight.press("jobs", deck).press("jobs", deck))
    }

    @Test
    fun picksOtherUnits() {
        // From a favorite with something typed in: 100 USD to JPY.
        var e = type(listOf("4", "2", "from", "=EUR"))
        assertEquals("42 EUR", e.shown(deck).question())
        assertEquals("JPY", e.shown(deck).to.id)
        assertNull(e.at(deck))
        // Without typing, the favorite's amount stays.
        assertEquals("100 USD", type(listOf("to", "=GBP")).shown(deck).question())
        // The one on the other side: they trade places.
        e = type(listOf("from", "=JPY"), from = e)
        assertEquals(listOf("JPY", "EUR"), e.shown(deck).let { listOf(it.from.id, it.to.id) })
        e = type(listOf("swap", "to", "=EUR"), from = e)
        assertEquals(listOf("JPY", "EUR"), e.shown(deck).let { listOf(it.from.id, it.to.id) })
        // The amount is still there, but typing starts over.
        assertEquals("42 JPY", e.shown(deck).question())
        assertEquals("4 JPY", e.press("back", deck).shown(deck).question())
        assertEquals("9 JPY", e.press("9", deck).shown(deck).question())
        // Typing closes a list that's open.
        assertEquals("", type(listOf("from", "5")).menu)

        val cup = Entry(deck.favorites[8].id)
        assertEquals("1 ½ cup", cup.shown(deck).question())
        val honey = type(listOf("thing", "=Honey"), from = cup)
        assertEquals("1 ½ cup", honey.shown(deck).question())
        assertEquals("504 g", honey.shown(deck).full())
        val third = type(listOf("to", "=g"), from = Entry(deck.favorites[9].id))
        assertEquals("⅓ cup", third.shown(deck).question())
        assertEquals("uk", JSONObject(third.shown(deck).encode()).getString("system"))
    }

    @Test
    fun listsFitOnTheWidget() {
        fun pages(entry: Entry) =
            generateSequence(entry) { it.press("more", deck) }.map { it.choices(deck) }

        for (start in deck.jobs.map { Entry(null, false, it.id, it.from, it.to, it.thing) } +
            deck.favorites.map { Entry(it.id) }) {
            val s = start.shown(deck)
            for ((menu, now) in mapOf("from" to s.from.id, "to" to s.to.id, "thing" to s.thing?.id)) {
                if (now == null) continue
                val first = pages(start.press(menu, deck)).take(20).toList()
                assertTrue(first.all { it.size <= Entry.PER_PAGE && it.last().key == "close" })
                val all = first.flatten()
                assertEquals("$now in $menu", setOf("=$now"), all.filter { it.chosen }.map { it.key }.toSet())
                // Picking what's already there changes nothing you can see.
                val same = start.press(menu, deck).press("=$now", deck).shown(deck)
                assertEquals(s.full(), same.full())
            }
        }
        // Metals trade weight for money, never weight for weight.
        val gold = deck.job("metals").let { Entry(null, false, it.id, it.from, it.to, it.thing) }
        assertEquals(listOf("=g", "=ozt", "=kg", "close"), gold.press("from", deck).choices(deck).map { it.key })
        assertTrue(gold.press("to", deck).choices(deck).none { it.key == "=g" })
        assertEquals("24k gold", gold.press("thing", deck).choices(deck).single { it.chosen }.label)
    }

    @Test
    fun remembersAndForgives() {
        val entry = type(listOf("next", "4", ".", "swap", "from"))
        assertEquals(entry, Entry.decode(entry.encode()))
        val own = type(listOf("jobs", "=weight", "to", "=st", "7"))
        assertEquals(own, Entry.decode(own.encode()))
        assertEquals(Entry(), Entry.decode("junk"))
        assertEquals(Entry(), Entry.decode(null))
        // What version 1.13 kept.
        assertEquals(0, Entry.decode("""{"card":"x","swapped":false,"text":null}""").at(deck))
        // And the data it was given.
        for (json in listOf(null, "junk", "[]", "[{}]", "{}")) assertNull(readDeck(json))
        // A favorite that was removed in the app: back to the first one.
        assertEquals(0, Entry("gone").at(deck))
        // A converter or unit that's gone.
        assertEquals("100 USD", Entry(null, job = "gone").shown(deck).question())
        assertEquals("1 kg", Entry(null, job = "weight", from = "gone", to = "lb").shown(deck).question())
        assertEquals("volume-us", Entry(null, job = "volume-uk", from = "l", to = "gal").shown(deck).job.id)
        // Reordering favorites doesn't change what a widget shows.
        val turned =
            JSONObject(decks[0].getString("deck")).apply {
                val old = getJSONArray("favorites")
                put("favorites", JSONArray(List(old.length()) { old[old.length() - 1 - it] }))
            }
        assertEquals(deck.favorites.size - 2, entry.at(readDeck("$turned")!!))
        // Keys that don't exist do nothing.
        assertEquals(entry.copy(menu = ""), entry.press("what", deck))
        assertEquals(Entry(), Entry().press("=USD", deck))
    }
}
