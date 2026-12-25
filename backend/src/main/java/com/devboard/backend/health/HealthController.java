package com.devboard.backend.health;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;

@RestController
@RequestMapping("/api")
public class HealthController {

    record HealthResponse(String status, Instant timestamp) {}

    @GetMapping("/health")
    HealthResponse health() {
        return new HealthResponse("API Online", Instant.now());
    }
}
