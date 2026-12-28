package in.cloudscale;

import java.time.Duration;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@SpringBootApplication
@RestController
public class Results {
    public static void main(String[] args) { SpringApplication.run(Results.class, args); }

    private final JdbcTemplate db;
    private final StringRedisTemplate redis;

    public Results(JdbcTemplate db, StringRedisTemplate redis) {
        this.db = db;
        this.redis = redis;
    }

    @Value("${DEMO_PASSWORD}") String password;
    @Value("${CACHE_ON:true}") boolean caching;
    @Value("${RELEASE_NAME:v1}") String release;
    @Value("${HOSTNAME:local}") String host;

    record Query(int student, String password) {}
    record Report(int student, int score, String cache, String release, String host) {}

    @PostMapping("/api/result")
    Report lookup(@RequestBody Query request) {
        if (!password.equals(request.password())) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        int id = request.student();
        if (id < 1 || id > 1000) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        String key = "score:" + id;
        String hit = caching ? redis.opsForValue().get(key) : null;
        if (hit != null) return new Report(id, Integer.parseInt(hit), "HIT", release, host);
        int score = db.queryForObject("select score from marks where student=?", Integer.class, id);
        if (caching) redis.opsForValue().set(key, Integer.toString(score), Duration.ofMinutes(5));
        return new Report(id, score, caching ? "MISS" : "OFF", release, host);
    }

    // A deliberate lab fault only in the candidate. The process remains healthy.
    @GetMapping("/api/check")
    Map<String,Object> check() {
        int score = lookup(new Query(42, password)).score();
        return Map.of("ok", score == 82 && !release.equals("bad"), "release", release, "host", host);
    }
}
