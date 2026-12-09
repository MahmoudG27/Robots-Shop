package com.mg.robotshop.shipping;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;

/**
 * Runs every repository query against the real entity mappings and the same
 * table layout as production (H2 in MySQL mode). Hibernate 6 validates JPQL
 * when the context starts, so an incompatible query fails here, not in AKS.
 */
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
class RepositoryTest {

    @Autowired
    private CityRepository cityRepo;

    @Autowired
    private CodeRepository codeRepo;

    @Test
    void codesSortedByName() {
        Iterable<Code> codes = codeRepo.findAll(Sort.by(Sort.Direction.ASC, "name"));
        assertThat(codes).extracting(Code::getName).containsExactly("Andorra", "Egypt");
    }

    @Test
    void findFirstByCode() {
        assertThat(codeRepo.findFirstByCode("eg").getName()).isEqualTo("Egypt");
        assertThat(codeRepo.findFirstByCode("zz")).isNull();
    }

    @Test
    void citiesByCountryCode() {
        List<City> cities = cityRepo.findByCode("ad");
        assertThat(cities).hasSize(1);
        City city = cities.get(0);
        assertThat(city.getName()).isEqualTo("Andorra la Vella");
        assertThat(city.getLatitude()).isEqualTo(42.5063);
    }

    @Test
    void matchUsesPrefixAndLimit() {
        assertThat(cityRepo.match("eg", "ale", PageRequest.of(0, 10)))
                .extracting(City::getName).containsExactly("Alexandria");

        // 15 "giza*" rows exist; the Pageable must cap the result at 10 in SQL
        assertThat(cityRepo.match("eg", "giza", PageRequest.of(0, 10))).hasSize(10);

        // country code is part of the filter
        assertThat(cityRepo.match("ad", "ale", PageRequest.of(0, 10))).isEmpty();
    }

    @Test
    void findByIdAndDistance() {
        City cairo = cityRepo.findByCode("eg").stream()
                .filter(c -> c.getCity().equals("cairo")).findFirst().orElseThrow();

        City reloaded = cityRepo.findById(cairo.getId()).orElseThrow();
        // distance from the shipping origin (Cairo) to Cairo itself
        assertThat(new Calculator(reloaded).getDistance(30.0444, 31.2357)).isZero();
        assertThat(cityRepo.count()).isEqualTo(19);
    }
}
