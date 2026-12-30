package com.hanson.trackr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

class RunTest {
    private fun metres(lat: Double, east: Double, north: Double) = (lat + north / 111_194.93) to (-52.7 + east / (111_194.93 * cos(lat * PI / 180)))

    /** A walk and a run around a 400 m track, with GPS that's off by a few metres every second, like a real phone. */
    @Test fun noisyTrackMeasuresClose() {
        for ((speed, noise) in listOf(1.4 to 1.0, 1.4 to 2.0, 3.2 to 1.5, 3.2 to 3.0)) {
            val random = Random(7); val r = 400 / (2 * PI); val filter = RouteFilter()
            var total = 0.0; var driftX = 0.0; var driftY = 0.0
            val seconds = (3000 / speed).toInt()
            for (t in 0..seconds) {
                // Real GPS error drifts slowly instead of jumping about.
                driftX = driftX * 0.95 + (random.nextDouble() - 0.5) * noise * 0.6; driftY = driftY * 0.95 + (random.nextDouble() - 0.5) * noise * 0.6
                val a = t * speed / r
                val (lat, lon) = metres(47.56, r * cos(a) + driftX, r * sin(a) + driftY)
                filter.add(lat, lon, 3 + noise, t.toDouble())?.let { total += it.meters }
            }
            println("speed $speed noise $noise: ${total.toInt()} of ${(seconds * speed).toInt()}")
            assertEquals(seconds * speed, total, seconds * speed * 0.04)
        }
    }

    @Test fun standingStillAddsNothing() {
        val random = Random(3); val filter = RouteFilter(); var total = 0.0; var x = 0.0; var y = 0.0
        for (t in 0..600) { x = x * 0.97 + (random.nextDouble() - 0.5) * 0.8; y = y * 0.97 + (random.nextDouble() - 0.5) * 0.8; val (lat, lon) = metres(47.56, x, y); filter.add(lat, lon, 6.0, t.toDouble())?.let { total += it.meters } }
        assertTrue("ten minutes at a crossing added $total m", total < 40)
    }

    @Test fun jumpsAreThrownOut() {
        val filter = RouteFilter(); var total = 0.0
        for (t in 0..100) { val (lat, lon) = metres(47.56, t * 3.0 + if (t == 50) 400.0 else 0.0, 0.0); filter.add(lat, lon, 5.0, t.toDouble())?.let { total += it.meters } }
        assertEquals(300.0, total, 12.0)
    }

    @Test fun splitsAndCorrecting() {
        var live = LiveRun(kind = RunKind.Run, treadmill = true, parts = listOf(LiveRun.Part(0.0)))
        // Five minutes a kilometre, then six.
        for (i in 1..100) live = live.advance(i * 10.0, i * 3.0)
        for (i in 1..150) live = live.advance(1000 + i * 10.0, 300 + i * 3.6)
        val log = live.copy(counted = 2500.0, parts = listOf(LiveRun.Part(0.0, 840.0))).log(70.0, 840.0)
        assertEquals(listOf(300.0, 360.0, 180.0), log.splits(false).map { Math.round(it.seconds).toDouble() })
        assertEquals(840.0, log.splits(true).sumOf { it.seconds }, 0.5)
        val fixed = log.corrected(3000.0)
        assertEquals("3.00", Runs.distance(fixed.meters, false)); assertEquals(3, fixed.splits(false).size); assertEquals(840.0, fixed.splits(false).sumOf { it.seconds }, 0.5)
        assertEquals("4:40", Runs.paceText(fixed.pace(false))); assertEquals("1:24:44", Runs.time(5084.0))
    }

    /** Your stride gets closer each time you type in what the treadmill said. */
    @Test fun treadmillLearns() {
        var strides = Strides()
        val errors = (1..4).map { val counted = 4000.0; val guess = counted * strides.factor(RunKind.Run); strides = strides.learn(RunKind.Run, counted, 4600.0, 0.6); kotlin.math.abs(guess - 4600) }
        assertTrue(errors[0] == 600.0 && errors[1] < 1)
        val walk = StepDistance(175.0, RunKind.Walk); for (t in 1..600) walk.add((t * 1.85).toInt(), t.toDouble())
        val run = StepDistance(175.0, RunKind.Run); for (t in 1..600) run.add((t * 2.75).toInt(), t.toDouble())
        // Ten minutes: a walk of about 5 km/h and a run of about 10.
        assertTrue("walk ${walk.meters}", walk.meters in 750.0..900.0); assertTrue("run ${run.meters}", run.meters in 1550.0..1850.0)
    }

    @Test fun endsStayPrivate() {
        val line = (0..100).map { RoutePoint(47.56 + it * 20 / 111_194.93, -52.7, 1) }
        val shown = Runs.hidingEnds(line)
        assertTrue(shown.isNotEmpty() && Runs.apart(shown.first(), line.first()) >= 199 && Runs.apart(shown.last(), line.last()) >= 199)
        // Out and back past the same door.
        val back = Runs.hidingEnds(line + line.reversed()); assertTrue(back.none { Runs.apart(it, line.first()) < 119 })
    }

    @Test fun workouts() {
        val routine = WorkoutRoutine(id = "R", name = "Push", exercises = listOf(Exercise(name = "Bench", sets = 2)))
        var d = AppData(routines = listOf(routine)).startWorkout(routine)
        val e = d.activeWorkout!!.exercises.single(); assertEquals(2, e.sets.size)
        d = d.changeSet(e.id, e.sets[0].id) { it.copy(weight = 135.0, reps = 8, done = true) }.setRest(60, e)
        assertEquals(60, d.routines.single().exercises.single().rest)
        d = d.finishWorkout("2026-12-30")
        assertEquals(1, d.workouts.single().exercises.single().sets.size); assertTrue("R" in d.done.getValue("2026-12-30"))
        assertEquals(135.0, d.startWorkout(routine).activeWorkout!!.exercises.single().sets[1].weight, 0.0); assertEquals("Bench", d.records.single().name)
    }
}
