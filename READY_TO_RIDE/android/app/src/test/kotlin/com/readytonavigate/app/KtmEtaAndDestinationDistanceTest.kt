package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Test

/**
 * Unit tests for Change 2: TFT ETA & Destination Distance parsing and 16-char summary formatting.
 */
class KtmEtaAndDestinationDistanceTest {

    private val listener = KtmNavListenerService()

    @Test
    fun test1_parsesHourOnlyFormats_2hrAnd2hrs() {
        val (eta1, dist1) = listener.parseDestinationDetails(
            title = "500 m",
            text = "Turn right onto MG Road",
            subText = "2 hr • 120 km",
            bigText = "",
            nextTurnDistance = "500 m"
        )
        assertEquals("2 hr", eta1)
        assertEquals("120 km", dist1)

        val (eta2, dist2) = listener.parseDestinationDetails(
            title = "500 m",
            text = "Turn right onto MG Road",
            subText = "2 hrs • 118 km",
            bigText = "",
            nextTurnDistance = "500 m"
        )
        assertEquals("2 hrs", eta2)
        assertEquals("118 km", dist2)
    }

    @Test
    fun test2_parsesMixedDurationFormats_2hr15minAnd1hour20minutes() {
        val comps1 = listener.parseNavigationComponents(
            title = "350 m",
            text = "Turn left onto NH44",
            subText = "2 hr 15 min • 124.5 km",
            bigText = ""
        )
        assertEquals("2 hr 15 min", comps1.destinationEta)
        assertEquals("124.5 km", comps1.destinationDistance)

        val comps2 = listener.parseNavigationComponents(
            title = "350 m",
            text = "Turn left onto NH44",
            subText = "1 hour 20 minutes • 65.2 km",
            bigText = ""
        )
        assertEquals("1 hour 20 minutes", comps2.destinationEta)
        assertEquals("65.2 km", comps2.destinationDistance)
    }

    @Test
    fun test3_parses1h20mWithoutMisinterpreting20mAsDistance() {
        val (eta1, dist1) = listener.parseDestinationDetails(
            title = "400 m",
            text = "Continue onto ORR",
            subText = "1h 20m • 64.8 km",
            bigText = "",
            nextTurnDistance = "400 m"
        )
        assertEquals("1h 20m", eta1)
        assertEquals("64.8 km", dist1)

        // When no destination distance is present alongside "1h 20m", "20m" must NOT become remainingDistance
        val (eta2, dist2) = listener.parseDestinationDetails(
            title = "400 m",
            text = "Continue onto ORR",
            subText = "1h 20m",
            bigText = "",
            nextTurnDistance = "400 m"
        )
        assertEquals("1h 20m", eta2)
        assertEquals("", dist2)
    }

    @Test
    fun test4_parsesMinutesOnlyFormat_45min() {
        val (eta, dist) = listener.parseDestinationDetails(
            title = "200 m",
            text = "Turn left",
            subText = "45 min • 8.2 km",
            bigText = "",
            nextTurnDistance = "200 m"
        )
        assertEquals("45 min", eta)
        assertEquals("8.2 km", dist)
    }

    @Test
    fun test5_handlesMissingAndMalformedEtaSafely() {
        // Missing ETA, distance present
        val (etaMissing, distPresent) = listener.parseDestinationDetails(
            title = "150 m",
            text = "Turn right",
            subText = "12.4 km",
            bigText = "",
            nextTurnDistance = "150 m"
        )
        assertEquals("", etaMissing)
        assertEquals("12.4 km", distPresent)

        // Malformed ETA
        val (etaMalformed, distMalformed) = listener.parseDestinationDetails(
            title = "150 m",
            text = "Calculating route...",
            subText = "-- • --",
            bigText = "",
            nextTurnDistance = "150 m"
        )
        assertEquals("", etaMalformed)
        assertEquals("", distMalformed)
    }

    @Test
    fun test6_etaUpdatesAndNoStaleEtaRetentionAcrossCalls() {
        val (eta1, dist1) = listener.parseDestinationDetails(
            title = "500 m",
            text = "Turn left",
            subText = "1h 20m • 64.0 km",
            bigText = "",
            nextTurnDistance = "500 m"
        )
        assertEquals("1h 20m", eta1)
        assertEquals("64.0 km", dist1)

        // Subsequent update with shorter ETA
        val (eta2, dist2) = listener.parseDestinationDetails(
            title = "200 m",
            text = "Turn right",
            subText = "12 min • 5.1 km",
            bigText = "",
            nextTurnDistance = "200 m"
        )
        assertEquals("12 min", eta2)
        assertEquals("5.1 km", dist2)

        // Ended/blank session must not retain stale ETA
        val (etaCleared, distCleared) = listener.parseDestinationDetails(
            title = "Arrived",
            text = "You have arrived at your destination",
            subText = "",
            bigText = "",
            nextTurnDistance = ""
        )
        assertEquals("", etaCleared)
        assertEquals("", distCleared)
    }

    @Test
    fun test7_preservesDestinationDistanceWhenEqualToNextTurnDistance() {
        val (eta, dist) = listener.parseDestinationDetails(
            title = "350 m",
            text = "Turn right onto 1st Cross",
            subText = "1 min • 350 m",
            bigText = "",
            nextTurnDistance = "350 m"
        )
        assertEquals("1 min", eta)
        assertEquals("350 m", dist)

        // Also when "In 350 m" and summary "1 min • 350 m" appear in the same field
        val (eta2, dist2) = listener.parseDestinationDetails(
            title = "Turn right",
            text = "In 350 m • 1 min • 350 m",
            subText = "",
            bigText = "",
            nextTurnDistance = "350 m"
        )
        assertEquals("1 min", eta2)
        assertEquals("350 m", dist2)
    }

    @Test
    fun test8_distinguishesDifferentNextTurnAndDestinationDistances() {
        val (eta, dist) = listener.parseDestinationDetails(
            title = "In 350 m",
            text = "Turn left onto Residency Rd",
            subText = "18 min • 7.4 km",
            bigText = "",
            nextTurnDistance = "350 m"
        )
        assertEquals("18 min", eta)
        assertEquals("7.4 km", dist)
    }

    @Test
    fun test9_formatDestinationSummaryFits16AsciiCharsWithoutMidTokenTruncation() {
        val s1 = KtmBccuBleManager.formatDestinationSummary("1 hr 25 min", "124.5 km")
        assertTrue("Expected <= 16 chars, got '$s1'", s1.length <= 16)
        assertEquals("1h25m 124.5 km", s1)

        val s2 = KtmBccuBleManager.formatDestinationSummary("12:45 PM", "124.5 km")
        assertTrue("Expected <= 16 chars, got '$s2'", s2.length <= 16)
        assertEquals("12:45PM 124.5 km", s2)

        val s3 = KtmBccuBleManager.formatDestinationSummary("45 min", "8.2 km")
        assertTrue("Expected <= 16 chars, got '$s3'", s3.length <= 16)
        assertEquals("45 min 8.2 km", s3)

        val s4 = KtmBccuBleManager.formatDestinationSummary("10 hr 25 min", "1234.5 km")
        assertTrue("Expected <= 16 chars, got '$s4'", s4.length <= 16)
        assertEquals("10h25m 1234.5 km", s4)

        val s4b = KtmBccuBleManager.formatDestinationSummary("10 hr 25 min", "12345.5 km")
        assertTrue("Expected <= 16 chars, got '$s4b'", s4b.length <= 16)
        assertEquals("10h25m 12345.5km", s4b)

        // When even compacted ETA + dist > 16 chars, never cut mid-token: pick compacted ETA cleanly
        val s5 = KtmBccuBleManager.formatDestinationSummary("100 hr 25 min", "12345.5 km")
        assertTrue("Expected <= 16 chars, got '$s5'", s5.length <= 16)
        assertEquals("100h25m", s5)
    }
}
