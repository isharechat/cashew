package com.cashew.meta;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.util.UUID;

@Repository
public class AppMetaRepository {

    private final JdbcClient jdbcClient;

    public AppMetaRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public AppMeta getMeta() {
        return jdbcClient.sql("""
                        SELECT instance_id, sync_epoch, auth_epoch
                        FROM app_meta
                        WHERE singleton_id = 1
                        """)
                .query((rs, rowNum) -> new AppMeta(
                        rs.getObject("instance_id", UUID.class),
                        rs.getLong("sync_epoch"),
                        rs.getLong("auth_epoch")
                ))
                .single();
    }
}
