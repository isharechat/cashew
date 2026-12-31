package com.cashew.sync;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.config.CashewProperties;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;

@Service
public class SyncHandshakeService {

    private final AppMetaRepository appMetaRepository;
    private final CashewProperties properties;
    private final JdbcClient jdbcClient;
    private final Clock clock;

    public SyncHandshakeService(
            AppMetaRepository appMetaRepository,
            CashewProperties properties,
            JdbcClient jdbcClient,
            Clock clock
    ) {
        this.appMetaRepository = appMetaRepository;
        this.properties = properties;
        this.jdbcClient = jdbcClient;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public SyncDtos.SyncHandshakeResponse handshake(AuthenticatedUser actor, SyncDtos.SyncHandshakeRequest req) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(req.instanceId())) {
            throw new ApiException(
                    HttpStatus.CONFLICT,
                    ErrorCode.INSTANCE_ID_MISMATCH,
                    "instance_id does not match current server instance"
            );
        }
        if (req.clientProtocolVersion() != properties.protocolVersion()) {
            throw new ApiException(
                    HttpStatus.UPGRADE_REQUIRED,
                    ErrorCode.PROTOCOL_VERSION_UNSUPPORTED,
                    "Client protocol version " + req.clientProtocolVersion()
                            + " is unsupported; server requires " + properties.protocolVersion()
            );
        }
        if (!isClientVersionCompatible(req.clientVersion(), properties.minimumClientVersion())) {
            throw new ApiException(
                    HttpStatus.UPGRADE_REQUIRED,
                    ErrorCode.PROTOCOL_VERSION_UNSUPPORTED,
                    "Client version " + req.clientVersion()
                            + " is below minimum supported version " + properties.minimumClientVersion()
            );
        }

        long clientSyncEpoch = parseUint64(req.clientSyncEpoch(), "client_sync_epoch");
        boolean syncEpochChanged = clientSyncEpoch != meta.syncEpoch();

        long userLatestSeq = jdbcClient.sql("""
                        SELECT current_seq FROM user_seq_counters WHERE user_id = :userId
                        """)
                .param("userId", actor.user().id())
                .query(Long.class)
                .optional()
                .orElse(0L);

        List<SyncDtos.LedgerManifestEntry> ledgers = jdbcClient.sql("""
                        SELECT
                            l.id AS ledger_id,
                            l.name AS name,
                            lm.role AS role,
                            lm.membership_epoch AS membership_epoch,
                            l.ledger_version AS ledger_version,
                            l.content_epoch AS content_epoch,
                            lm.hidden_at AS hidden_at,
                            COALESCE(lsc.current_seq, 0) AS latest_seq
                        FROM ledger_members lm
                        JOIN ledgers l ON l.id = lm.ledger_id
                        LEFT JOIN ledger_seq_counters lsc ON lsc.ledger_id = l.id
                        WHERE lm.user_id = :userId
                          AND lm.status = 'active'
                          AND l.deleted_at IS NULL
                        ORDER BY l.is_initial DESC, l.created_at ASC, l.id ASC
                        """)
                .param("userId", actor.user().id())
                .query((rs, rowNum) -> {
                    OffsetDateTime hiddenAt = rs.getObject("hidden_at", OffsetDateTime.class);
                    return new SyncDtos.LedgerManifestEntry(
                            rs.getObject("ledger_id", UUID.class),
                            rs.getString("name"),
                            rs.getString("role"),
                            Uint64Strings.format(rs.getLong("membership_epoch")),
                            Uint64Strings.format(rs.getLong("ledger_version")),
                            Uint64Strings.format(rs.getLong("content_epoch")),
                            hiddenAt == null ? null : TimeFormatters.toBizOffsetDateTime(hiddenAt.toInstant()),
                            Uint64Strings.format(rs.getLong("latest_seq"))
                    );
                })
                .list();

        Set<UUID> activeLedgerIds = new HashSet<>();
        for (SyncDtos.LedgerManifestEntry entry : ledgers) {
            activeLedgerIds.add(entry.ledgerId());
        }

        List<UUID> revokedLedgerIds = new ArrayList<>();
        if (req.knownLedgerIds() != null) {
            for (UUID knownId : req.knownLedgerIds()) {
                if (knownId != null && !activeLedgerIds.contains(knownId) && !revokedLedgerIds.contains(knownId)) {
                    revokedLedgerIds.add(knownId);
                }
            }
        }

        return new SyncDtos.SyncHandshakeResponse(
                meta.instanceId(),
                properties.protocolVersion(),
                properties.minimumClientVersion(),
                Uint64Strings.format(meta.syncEpoch()),
                Uint64Strings.format(meta.authEpoch()),
                TimeFormatters.toBizOffsetDateTime(clock.instant()),
                syncEpochChanged,
                Uint64Strings.format(userLatestSeq),
                ledgers,
                revokedLedgerIds
        );
    }

    static boolean isClientVersionCompatible(String current, String minimum) {
        int[] cur = parseSemver(current);
        int[] min = parseSemver(minimum);
        if (cur == null || min == null) {
            return false;
        }
        for (int i = 0; i < 3; i++) {
            if (cur[i] != min[i]) {
                return cur[i] > min[i];
            }
        }
        return true;
    }

    private static int[] parseSemver(String raw) {
        if (raw == null) return null;
        String core = raw.trim().split("[-+]")[0];
        String[] parts = core.split("\\.");
        if (parts.length != 3) return null;
        int[] out = new int[3];
        for (int i = 0; i < 3; i++) {
            try {
                out[i] = Integer.parseInt(parts[i]);
                if (out[i] < 0) return null;
            } catch (NumberFormatException ex) {
                return null;
            }
        }
        return out;
    }

    static long parseUint64(String raw, String fieldName) {
        try {
            long value = Long.parseLong(raw);
            if (value < 0L) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        fieldName + " must be a non-negative uint64 string");
            }
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be a valid uint64 string");
        }
    }
}
