package com.mg.robotshop.shipping;

import org.springframework.data.repository.CrudRepository;
import org.springframework.data.repository.PagingAndSortingRepository;

// Spring Data 3: PagingAndSortingRepository no longer extends CrudRepository,
// so both are listed to keep findAll()/findById()/count().
public interface CodeRepository extends CrudRepository<Code, Long>, PagingAndSortingRepository<Code, Long> {

    Code findFirstByCode(String code);
}
