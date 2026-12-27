package com.together.domain

import com.together.protocol.*
import org.junit.Assert.*
import org.junit.Test
import kotlin.system.measureNanoTime

class FinanceStatisticsTest {
    @Test
    fun mixedLedger() {
        val data = Snapshot()
        val user = "00000000-0000-0000-0000-000000000001"
        for (i in 0 until 1000) {
            val id = stableId("entry-$i")
            val op = SyncOperation(id, user, user, id, if (i%5==0) "reserveEntry" else "expense",
                "create", i+1L, emptyMap(), 1791532800000)
            val fields = mapOf(
                "amount" to logData(Amount.create(if(i%5==0) "50.00" else "1.25").json()),
                "status" to LogValue.string(when(i%5){1->"skipped"; 2->"provisional"; else->"reconciled"}),
                "payment" to logData((if(i%5==3) Payment("personal",listOf(user)) else Payment("reserves",emptyList())).json())
            )
            data.entities[id] = ProjectedEntity(op, fields)
        }
        val expected = FinanceProjection.Statistics(75000,50000,mapOf(user to 25000L),950000,975000,25000)
        fun checkTotal() = assertEquals(expected,FinanceProjection.statistics(data))
        repeat(8) { checkTotal() }
        val samples = List(40) { measureNanoTime { checkTotal() } }
        println("ledger samples ns: " + samples.joinToString(","))
        val entry = data.entities.values.first()
        val changed = entry.fields + ("amount" to logData(Amount.create("42.00").json()))
        data.entities[entry.id] = entry.copy(fields = changed)
        assertEquals(949200L, FinanceProjection.statistics(data).bookBalance)
        assertEquals(4200L, FinanceProjection.statistics(data) { it.id == entry.id }.bookBalance)
        data.entities[entry.id] = entry.copy(deletedAt=1791532800001)
        assertEquals(945000L,FinanceProjection.statistics(data).bookBalance)
    }
}
