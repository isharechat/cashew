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
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashSet;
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

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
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

        Set<UUID> revokedSet = new LinkedHashSet<>();
        if (req.knownLedgerIds() != null) {
            for (UUID knownId : req.knownLedgerIds()) {
                if (knownId != null && !activeLedgerIds.contains(knownId)) {
                    revokedSet.add(knownId);
                }
            }
        }
        List<UUID> revokedLedgerIds = new ArrayList<>(revokedSet);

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
        Semver cur = parseSemver(current);
        Semver min = parseSemver(minimum);
        if (cur == null || min == null) {
            return false;
        }
        return cur.compareTo(min) >= 0;
    }

    private record Semver(int major, int minor, int patch, String[] prerelease) implements Comparable<Semver> {
        @Override
        public int compareTo(Semver o) {
            if (major != o.major) return Integer.compare(major, o.major);
            if (minor != o.minor) return Integer.compare(minor, o.minor);
            if (patch != o.patch) return Integer.compare(patch, o.patch);
            boolean thisPre = prerelease.length > 0;
            boolean otherPre = o.prerelease.length > 0;
            if (!thisPre && !otherPre) return 0;
            if (!thisPre) return 1;  // 1.0.0 > 1.0.0-alpha
            if (!otherPre) return -1; // 1.0.0-alpha < 1.0.0
            int len = Math.min(prerelease.length, o.prerelease.length);
            for (int i = 0; i < len; i++) {
                String a = prerelease[i];
                String b = o.prerelease[i];
                if (a.equals(b)) continue;
                boolean aNum = isDigits(a);
                boolean bNum = isDigits(b);
                if (aNum && bNum) {
                    int cmp = Long.compare(Long.parseLong(a), Long.parseLong(b));
                    if (cmp != 0) return cmp;
                } else if (aNum != bNum) {
                    return aNum ? -1 : 1; // numeric identifiers have lower precedence than non-numeric (SemVer 2.0)
                } else {
                    int cmp = a.compareTo(b);
                    if (cmp != 0) return cmp;
                }
            }
            return Integer.compare(prerelease.length, o.prerelease.length);
        }
    }

    private static boolean isDigits(String s) {
        if (s.isEmpty()) return false;
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c < '0' || c > '9') return false;
        }
        return s.length() <= 18;
    }

    private static Semver parseSemver(String raw) {
        if (raw == null) return null;
        String trimmed = raw.trim();
        int plusIdx = trimmed.indexOf('+');
        if (plusIdx >= 0) trimmed = trimmed.substring(0, plusIdx);
        String core = trimmed;
        String[] prerelease = new String[0];
        int dashIdx = trimmed.indexOf('-');
        if (dashIdx >= 0) {
            core = trimmed.substring(0, dashIdx);
            String prePart = trimmed.substring(dashIdx + 1);
            if (prePart.isEmpty()) return null;
            prerelease = prePart.split("\\.", -1);
            for (String id : prerelease) {
                if (id.isEmpty()) return null;
            }
        }
        String[] parts = core.split("\\.", -1);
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
        return new Semver(out[0], out[1], out[2], prerelease);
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
