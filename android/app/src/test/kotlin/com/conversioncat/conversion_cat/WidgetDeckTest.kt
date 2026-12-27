package com.conversioncat.conversion_cat

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class WidgetDeckTest {
    private val cases = JSONArray(javaClass.getResource("/widget_cases.json")!!.readText())

    private fun type(keys: List<String>, deck: List<Card>, from: Entry = Entry()) =
        keys.fold(from) { entry, key -> entry.press(key, deck) }

    /** Digits past the 15th are only rounding noise, in the app too. */
    private fun exactPart(answer: String): String {
        var digits = 0
        return answer.map { if (it.isDigit() && ++digits > 15) '0' else it }.joinToString("")
    }

    private fun typed(text: String) = text.map { it.toString() }

    /** The file comes from widget_deck_test.dart, so this is what the app itself says. */
    @Test
    fun answersMatchTheApp() {
        var checked = 0
        for (i in 0 until cases.length()) {
            val case = cases.getJSONObject(i)
            val deck = readDeck(case.getString("deck"))
            val expected = case.getJSONArray("cards")
            assertEquals(expected.length(), deck.size)
            deck.forEachIndexed { at, card ->
                for (swapped in listOf(false, true)) {
                    val side = expected.getJSONObject(at).getJSONArray("sides").getJSONObject(if (swapped) 1 else 0)
                    val start = Entry(card.id, swapped)
                    val s = start.side(card)
                    val preset = side.getJSONArray("preset")
                    assertEquals(preset[0], "${start.shown(card)} ${s.from}")
                    assertEquals(preset[1], "${s.answer(start.value(card))} ${s.to}")
                    val answers = side.getJSONObject("typed")
                    for (text in answers.keys()) {
                        val entry = type(typed(text), deck, start)
                        assertEquals(
                            "$text ${s.from}",
                            exactPart(answers.getString(text)),
                            exactPart("${s.answer(entry.value(card))} ${s.to}"),
                        )
                        checked++
                    }
                }
            }
        }
        assertTrue("$checked", checked > 1000)
    }

    @Test
    fun typing() {
        val deck = readDeck(cases.getJSONObject(0).getString("deck"))
        fun shown(vararg keys: String) = type(keys.toList(), deck).let { it.shown(deck[it.index(deck)]) }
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
        assertEquals("100", shown(*Array(deck.size) { "next" }))
    }

    @Test
    fun remembersAndForgives() {
        val deck = readDeck(cases.getJSONObject(0).getString("deck"))
        val entry = type(listOf("next", "4", ".", "swap"), deck)
        assertEquals(entry, Entry.decode(entry.encode()))
        assertEquals(Entry(deck[2].id), Entry.decode(Entry(deck[2].id).encode()))
        assertEquals(Entry(), Entry.decode("junk"))
        assertEquals(Entry(), Entry.decode(null))
        assertEquals(emptyList<Card>(), readDeck("junk"))
        assertEquals(emptyList<Card>(), readDeck(null))
        // A favorite that was removed in the app: back to the first one.
        assertEquals(0, Entry("gone").index(deck))
        // Reordering favorites doesn't change what a widget shows.
        assertEquals(deck.size - 2, entry.index(deck.reversed()))
    }

    @Test
    fun opensTheAppWithWhatWasTyped() {
        val deck = readDeck(cases.getJSONObject(0).getString("deck"))
        val entry = type(listOf("4", "2", ".", "5", "swap"), deck)
        val sent = JSONObject(entry.side(deck[0]).openWith(entry.value(deck[0])))
        assertEquals(42.5, sent.getDouble("amount"), 0.0)
        assertEquals("JPY", sent.getString("from"))
        assertEquals("USD", sent.getString("to"))
    }
}
