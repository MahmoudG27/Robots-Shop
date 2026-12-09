package com.mg.robotshop.shipping;

import java.util.*;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;

@RestController
public class ShippingController {

    private static final Logger logger =
            LoggerFactory.getLogger(ShippingController.class);

    // Origin used for distance calculation (Cairo)
    private static final double ORIGIN_LAT = 30.0444;
    private static final double ORIGIN_LON = 31.2357;

    // /memory and /free let anyone exhaust the heap; off unless explicitly enabled
    @Value("${CHAOS_ENDPOINTS_ENABLED:false}")
    private boolean chaosEndpointsEnabled;

    private static final List<byte[]> bytesGlobal =
            Collections.synchronizedList(new ArrayList<>());

    @Autowired
    private CityRepository cityRepo;

    @Autowired
    private CodeRepository codeRepo;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private CartHelper cartHelper;

    // ---------------- Memory test (chaos) ----------------
    private void requireChaosEnabled() {
        if (!chaosEndpointsEnabled) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        }
    }

    @GetMapping("/memory")
    public int memory() {
        requireChaosEnabled();
        byte[] bytes = new byte[25 * 1024 * 1024];
        Arrays.fill(bytes, (byte) 8);
        bytesGlobal.add(bytes);
        return bytesGlobal.size();
    }

    @GetMapping("/free")
    public int free() {
        requireChaosEnabled();
        bytesGlobal.clear();
        return bytesGlobal.size();
    }

    // ---------------- DB endpoints ----------------
    @GetMapping("/count")
    public long count() {
        return cityRepo.count();
    }

    @GetMapping("/codes")
    public Iterable<Code> codes() {
        return codeRepo.findAll(Sort.by(Sort.Direction.ASC, "name"));
    }

    @GetMapping("/cities/{code}")
    public List<City> cities(@PathVariable String code) {
        return cityRepo.findByCode(code);
    }

    @GetMapping("/match/{code}/{text}")
    public List<City> match(@PathVariable String code,
                            @PathVariable String text) {

        if (text.length() < 3) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "text too short"
            );
        }

        return cityRepo.match(code, text, PageRequest.of(0, 10));
    }

    // ---------------- Shipping calculation ----------------
    private Ship calculate(long cityId) {
        City city = cityRepo.findById(cityId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "city not found"
                ));

        long distance = new Calculator(city).getDistance(ORIGIN_LAT, ORIGIN_LON);
        double cost = Math.rint(distance * 5) / 100.0;

        Code country = codeRepo.findFirstByCode(city.getCode());
        String location = (country != null ? country.getName() + " " : "") + city.getName();

        return new Ship(cityId, distance, cost, location);
    }

    @GetMapping("/calc/{id}")
    public Ship calc(@PathVariable long id) {
        return calculate(id);
    }

    // ---------------- Cart integration ----------------
    // The client only tells us which city; cost is always recomputed here so a
    // client cannot set its own shipping price.
    @PostMapping(
            value = "/confirm/{id}",
            consumes = "application/json",
            produces = "application/json"
    )
    public String confirm(@PathVariable String id,
                          @RequestBody Map<String, Object> body) {

        long cityId;
        try {
            cityId = Long.parseLong(String.valueOf(body.get("cityId")));
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "cityId is required");
        }

        Ship ship = calculate(cityId);

        String shipJson;
        try {
            shipJson = objectMapper.writeValueAsString(ship);
        } catch (JsonProcessingException e) {
            logger.error("Failed to serialise shipping", e);
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR);
        }

        // throws ResponseStatusException (404 / 502 / 503) on cart errors
        return cartHelper.addToCart(id, shipJson);
    }
}
