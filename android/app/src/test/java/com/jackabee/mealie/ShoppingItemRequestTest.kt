package com.jackabee.mealie

import com.jackabee.mealie.data.api.MealieApi
import com.jackabee.mealie.data.api.MealieClient
import com.jackabee.mealie.data.model.MealieJson
import kotlinx.coroutines.test.runTest
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Verifies the shopping item requests match what Mealie's routes actually read. */
class ShoppingItemRequestTest {

    @Test
    fun `deleting an item names it in the path because Mealie ignores a DELETE body`() = runTest {
        val requests = mutableListOf<Request>()
        val http = OkHttpClient.Builder()
            .addInterceptor { chain ->
                requests += chain.request()
                Response.Builder()
                    .request(chain.request())
                    .protocol(Protocol.HTTP_1_1)
                    .code(200)
                    .message("OK")
                    .body("""{"message":"","error":false}""".toResponseBody("application/json".toMediaType()))
                    .build()
            }
            .build()
        val api = MealieApi(MealieClient(), MealieJson, http)

        api.deleteShoppingListItem("4f9c2b8e-1d2a-4c3b-9e8f-0a1b2c3d4e5f")

        val request = requests.single()
        assertEquals("DELETE", request.method)
        assertEquals(
            "/api/households/shopping/items/4f9c2b8e-1d2a-4c3b-9e8f-0a1b2c3d4e5f",
            request.url.encodedPath,
        )
        assertNull(request.body)
    }
}
