package in.cloudscale;

import org.junit.jupiter.api.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.data.redis.core.*;
import org.springframework.web.server.ResponseStatusException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class ResultsTest {
    JdbcTemplate db = mock(JdbcTemplate.class);
    StringRedisTemplate redis = mock(StringRedisTemplate.class);
    Results api = new Results(db, redis);
    @BeforeEach void setup() {
        api.password = "test";
        api.host = "test";
        api.release = "v1";
        when(db.queryForObject("select score from marks where student=?", Integer.class, 42)).thenReturn(82);
    }
    @Test void validAndFaultyRelease() {
        assertEquals(true, api.check().get("ok"));
        api.release="bad";
        assertEquals(false, api.check().get("ok"));
    }
    @Test void rejectsWrongCodeAndMissingRecord() {
        assertEquals(401, assertThrows(ResponseStatusException.class,
            () -> api.lookup(new Results.Query(42,"wrong"))).getStatusCode().value());
        assertEquals(404, assertThrows(ResponseStatusException.class,
            () -> api.lookup(new Results.Query(1001,"test"))).getStatusCode().value());
        verifyNoInteractions(db, redis);
    }
    @Test void cachesResults() {
        api.caching = true;
        ValueOperations<String,String> ops = mock(ValueOperations.class);
        when(redis.opsForValue()).thenReturn(ops);
        when(ops.get("score:42")).thenReturn(null,"82");
        var query = new Results.Query(42,"test");
        assertEquals("MISS", api.lookup(query).cache());
        verify(ops).set("score:42","82",java.time.Duration.ofMinutes(5));
        assertEquals("HIT", api.lookup(query).cache());
        verify(db,times(1)).queryForObject("select score from marks where student=?", Integer.class,42);
    }
}
