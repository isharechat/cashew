package com.cashew.ledger;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.WriteTransactionLockOrderer.LockedResources;
import com.cashew.common.WriteTransactionLockOrderer.LockPlan;
import com.cashew.common.WriteTransactionLockOrderer.LockSetChangedException;
import com.cashew.ledger.LedgerDtos.CategoryDto;
import com.cashew.sync.SyncDtos.SyncMutationItem;
import com.cashew.transaction.TransactionRepository;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

@Service
public class CategoryMutationService {
    public record Result(CategoryDto category, @JsonProperty("cascaded_child_ids") List<UUID> children,
                         @JsonProperty("paused_recurring_task_ids") List<UUID> paused) {}

    private final JdbcClient db;
    private final LedgerReadService reads;
    private final TransactionRepository transactions;

    public CategoryMutationService(JdbcClient db, LedgerReadService reads, TransactionRepository transactions) {
        this.db = db;
        this.reads = reads;
        this.transactions = transactions;
    }

    private record Task(UUID id, UUID owner, UUID account, UUID destination) {}

    private List<Task> affectedTasks(SyncMutationItem item) {
        return db.sql("""
                SELECT t.id,
                       t.user_id,
                       CASE WHEN COALESCE(t.txn_template->>'account_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                            THEN (t.txn_template->>'account_id')::uuid END,
                       CASE WHEN COALESCE(t.txn_template->>'to_account_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                            THEN (t.txn_template->>'to_account_id')::uuid END
                FROM recurring_tasks t JOIN categories c ON c.ledger_id=t.ledger_id
                    AND c.id::text=t.txn_template->>'category_id'
                WHERE t.ledger_id=:ledger AND t.enabled AND t.deleted_at IS NULL
                    AND (c.id=:id OR c.parent_id=:id) AND c.deleted_at IS NULL
                ORDER BY t.user_id,t.id
                """).param("ledger", item.ledgerId()).param("id", item.entityId())
                .query((rs, row) -> new Task(rs.getObject(1, UUID.class), rs.getObject(2, UUID.class),
                        rs.getObject(3, UUID.class), rs.getObject(4, UUID.class))).list();
    }

    public LockPlan lockPlan(SyncMutationItem item) {
        var accounts = new HashSet<UUID>();
        var users = new HashSet<UUID>();
        if ("archive".equals(item.operation())) {
            for (var task : affectedTasks(item)) {
                users.add(task.owner());
                if (task.account() != null) accounts.add(task.account());
                if (task.destination() != null) accounts.add(task.destination());
            }
        }
        return LockPlan.of(accounts, users, List.of(item.ledgerId()));
    }

    public Result apply(UUID user, SyncMutationItem item, LockedResources locked, Instant now) {
        UUID id = item.entityId();
        UUID ledger = item.ledgerId();
        var existing = find(ledger, id);
        boolean create = "create".equals(item.operation());
        if (create) {
            if (existing != null) throw conflict(ErrorCode.BASE_SEQ_CONFLICT);
            if (item.baseSeq() != null) throw invalid();
        } else {
            if (existing == null) throw conflict(ErrorCode.RESOURCE_NOT_FOUND);
            if (item.baseSeq() == null) throw invalid();
            if (existing.deletedAt() != null || !existing.lastSeq().equals(item.baseSeq())) {
                var code = existing.deletedAt() != null ? ErrorCode.TOMBSTONE_CONFLICT : ErrorCode.BASE_SEQ_CONFLICT;
                throw new ApiException(HttpStatus.CONFLICT, code, "Stale category", false, Map.of("server_record", existing));
            }
        }
        if (!item.payload().isObject()) throw invalid();
        List<UUID> children = List.of();
        List<UUID> paused = new ArrayList<>();
        switch (item.operation()) {
            case "create", "update" -> save(item, existing, locked, now);
            case "archive" -> {
                if (!item.payload().isEmpty()) throw invalid();
                if (existing.archivedAt() != null) throw conflict(ErrorCode.CATEGORY_ARCHIVED);
                var tasks = affectedTasks(item);
                for (var task : tasks) {
                    if (!locked.hasLockedUser(task.owner())
                            || (task.account() != null && !locked.hasLockedAccount(task.account()))
                            || (task.destination() != null && !locked.hasLockedAccount(task.destination()))) {
                        throw new LockSetChangedException("Category task references changed");
                    }
                }
                children = db.sql("""
                        SELECT id FROM categories WHERE ledger_id=:ledger AND parent_id=:id
                          AND archived_at IS NULL AND deleted_at IS NULL ORDER BY id
                        """).param("ledger", ledger).param("id", id).query(UUID.class).list();
                archive(id, locked.incrementLedgerSeq(ledger, now), now);
                for (var child : children) archive(child, locked.incrementLedgerSeq(ledger, now), now);
                for (var task : tasks) {
                    db.sql("""
                            UPDATE recurring_tasks SET enabled=false, next_run_at=NULL, paused_reason='category_archived',
                                updated_at=:now, last_seq=:seq WHERE id=:id
                            """).param("now", Timestamp.from(now)).param("seq", locked.incrementUserSeq(task.owner(), now))
                            .param("id", task.id()).update();
                    if (task.owner().equals(user)) paused.add(task.id());
                }
            }
            case "delete" -> {
                if (!item.payload().isEmpty()) throw invalid();
                if (hasChildren(id)) throw conflict(ErrorCode.CATEGORY_HAS_ACTIVE_CHILDREN);
                boolean referenced = db.sql("""
                        SELECT EXISTS (SELECT FROM transactions WHERE category_id=:id)
                            OR EXISTS (SELECT FROM recurring_tasks WHERE txn_template->>'category_id' = CAST(:id AS text))
                        """).param("id", id).query(Boolean.class).single();
                if (referenced) throw conflict(ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY);
                db.sql("UPDATE categories SET deleted_at=:now, updated_at=:now, last_seq=:seq WHERE id=:id")
                        .param("now", Timestamp.from(now)).param("seq", locked.incrementLedgerSeq(ledger, now))
                        .param("id", id).update();
            }
            default -> throw invalid();
        }
        transactions.incrementLedgerVersion(ledger, now);
        return new Result(find(ledger, id), children, paused);
    }

    private void archive(UUID id, long seq, Instant now) {
        db.sql("UPDATE categories SET archived_at=:now,updated_at=:now,last_seq=:seq WHERE id=:id")
                .param("now", Timestamp.from(now)).param("seq", seq).param("id", id).update();
    }

    private void save(SyncMutationItem item, CategoryDto existing, LockedResources locked, Instant now) {
        JsonNode p = item.payload();
        boolean create = existing == null;
        if (!Set.of("name", "kind", "parent_id", "icon", "sort").containsAll(p.propertyNames())) throw invalid();
        if (!create && (p.has("kind") || !p.has("sort"))) throw invalid();
        if (!create && existing.archivedAt() != null) throw conflict(ErrorCode.CATEGORY_ARCHIVED);
        String kind = create ? text(p, "kind") : existing.kind();
        if (!kind.equals("expense") && !kind.equals("income")) throw invalid();
        String name = text(p, "name");
        String icon = iconText(p, "icon");
        if (p.has("sort") && (!p.get("sort").isIntegralNumber() || !p.get("sort").canConvertToInt())) throw invalid();
        int sort = p.has("sort") ? p.get("sort").asInt() : 0;
        UUID parent = create ? null : existing.parentId();
        if (p.has("parent_id")) parent = p.get("parent_id").isNull() ? null : UUID.fromString(text(p, "parent_id"));
        UUID id = item.entityId();
        UUID ledger = item.ledgerId();
        if (create) {
            Integer activeCount = db.sql("""
                    SELECT COUNT(*) FROM categories WHERE ledger_id = :ledger AND deleted_at IS NULL
                    """).param("ledger", ledger).query(Integer.class).single();
            if (activeCount != null && activeCount >= MAX_CATEGORIES_PER_LEDGER) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Category count limit reached for ledger (" + MAX_CATEGORIES_PER_LEDGER + ")");
            }
        }
        if (parent != null) {
            if (parent.equals(id)) throw conflict(ErrorCode.CATEGORY_CYCLE_FORBIDDEN);
            if (!create && hasChildren(id)) throw conflict(ErrorCode.CATEGORY_HAS_ACTIVE_CHILDREN);
            var root = find(ledger, parent);
            if (root == null) throw conflict(ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN);
            if (!root.kind().equals(kind)) throw invalid();
            if (root.parentId() != null) throw conflict(ErrorCode.CATEGORY_DEPTH_EXCEEDED);
            if (root.deletedAt() != null) throw conflict(ErrorCode.TOMBSTONE_CONFLICT);
            if (root.archivedAt() != null) throw conflict(ErrorCode.CATEGORY_ARCHIVED);
        }
        try {
            var sql = create ? db.sql("""
                    INSERT INTO categories(id,ledger_id,kind,parent_id,name,icon,sort,created_at,updated_at,last_seq)
                    VALUES (:id,:ledger,:kind,:parent,:name,:icon,:sort,:now,:now,:seq)
                    """).param("ledger", ledger).param("kind", kind) : db.sql("""
                    UPDATE categories SET parent_id=:parent, name=:name, icon=:icon, sort=:sort,
                           updated_at=:now, last_seq=:seq WHERE id=:id
                    """);
            sql.param("id", id).param("parent", parent).param("name", name).param("icon", icon).param("sort", sort)
                    .param("now", Timestamp.from(now)).param("seq", locked.incrementLedgerSeq(ledger, now)).update();
        } catch (DuplicateKeyException ex) {
            throw conflict(ex.getMostSpecificCause().getMessage().contains("uq_categories_active_name")
                    ? ErrorCode.CATEGORY_NAME_CONFLICT : ErrorCode.BASE_SEQ_CONFLICT);
        }
    }

    private CategoryDto find(UUID ledger, UUID id) {
        return db.sql("SELECT * FROM categories WHERE ledger_id=:ledger AND id=:id")
                .param("ledger", ledger).param("id", id).query(reads::mapCategory).optional().orElse(null);
    }

    private boolean hasChildren(UUID id) {
        return db.sql("SELECT EXISTS (SELECT FROM categories WHERE parent_id=:id AND deleted_at IS NULL)")
                .param("id", id).query(Boolean.class).single();
    }

    private static final int MAX_CUSTOM_ICON_LEN = 65536;
    private static final int MAX_CUSTOM_ICON_DIMENSION = 512;
    private static final int MAX_CATEGORIES_PER_LEDGER = 500;
    private static final Pattern CUSTOM_ICON_DATA_URI = Pattern.compile(
            "^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$");

    private static String text(JsonNode p, String field) {
        if (!p.has(field) || !p.get(field).isTextual()) throw invalid();
        String value = p.get(field).asText().strip();
        if (value.isEmpty() || value.length() > 64) throw invalid();
        return value;
    }

    private static String iconText(JsonNode p, String field) {
        if (!p.has(field) || !p.get(field).isTextual()) throw invalid();
        String value = p.get(field).asText().strip();
        if (value.isEmpty()) throw invalid();
        if (value.startsWith("data:image/")) {
            if (value.length() > MAX_CUSTOM_ICON_LEN || !CUSTOM_ICON_DATA_URI.matcher(value).matches()) {
                throw invalid();
            }
            int comma = value.indexOf(',');
            String mime = value.substring("data:image/".length(), value.indexOf(';'));
            String b64 = value.substring(comma + 1);
            byte[] decoded;
            try {
                decoded = Base64.getDecoder().decode(b64);
            } catch (IllegalArgumentException ex) {
                throw invalid();
            }
            if (decoded.length < 12) throw invalid();
            validateDecodedImage(mime, decoded);
            return value;
        }
        if (value.length() > 64) throw invalid();
        return value;
    }

    private static void validateDecodedImage(String mime, byte[] bytes) {
        switch (mime) {
            case "png" -> {
                if (bytes.length < 24
                        || (bytes[0] & 0xFF) != 0x89 || bytes[1] != 'P' || bytes[2] != 'N' || bytes[3] != 'G'
                        || bytes[4] != 0x0D || bytes[5] != 0x0A || bytes[6] != 0x1A || bytes[7] != 0x0A) {
                    throw invalid();
                }
                int width = ((bytes[16] & 0xFF) << 24) | ((bytes[17] & 0xFF) << 16)
                        | ((bytes[18] & 0xFF) << 8) | (bytes[19] & 0xFF);
                int height = ((bytes[20] & 0xFF) << 24) | ((bytes[21] & 0xFF) << 16)
                        | ((bytes[22] & 0xFF) << 8) | (bytes[23] & 0xFF);
                checkDimensions(width, height);
                verifyWithImageIo(bytes);
            }
            case "jpeg" -> {
                if (bytes.length < 4
                        || (bytes[0] & 0xFF) != 0xFF || (bytes[1] & 0xFF) != 0xD8 || (bytes[2] & 0xFF) != 0xFF) {
                    throw invalid();
                }
                BufferedImage img = verifyWithImageIo(bytes);
                checkDimensions(img.getWidth(), img.getHeight());
            }
            case "webp" -> {
                if (bytes.length < 30
                        || bytes[0] != 'R' || bytes[1] != 'I' || bytes[2] != 'F' || bytes[3] != 'F'
                        || bytes[8] != 'W' || bytes[9] != 'E' || bytes[10] != 'B' || bytes[11] != 'P') {
                    throw invalid();
                }
                int[] dims = parseWebpDimensions(bytes);
                if (dims == null) throw invalid();
                checkDimensions(dims[0], dims[1]);
            }
            default -> throw invalid();
        }
    }

    private static BufferedImage verifyWithImageIo(byte[] bytes) {
        try {
            BufferedImage img = ImageIO.read(new ByteArrayInputStream(bytes));
            if (img == null) throw invalid();
            return img;
        } catch (IOException ex) {
            throw invalid();
        }
    }

    private static void checkDimensions(int width, int height) {
        if (width < 1 || height < 1 || width > MAX_CUSTOM_ICON_DIMENSION || height > MAX_CUSTOM_ICON_DIMENSION) {
            throw invalid();
        }
    }

    private static int[] parseWebpDimensions(byte[] b) {
        String chunk = new String(b, 12, 4, java.nio.charset.StandardCharsets.US_ASCII);
        if ("VP8 ".equals(chunk) && b.length >= 30) {
            if ((b[23] & 0xFF) != 0x9D || (b[24] & 0xFF) != 0x01 || (b[25] & 0xFF) != 0x2A) return null;
            int w = ((b[26] & 0xFF) | ((b[27] & 0xFF) << 8)) & 0x3FFF;
            int h = ((b[28] & 0xFF) | ((b[29] & 0xFF) << 8)) & 0x3FFF;
            return new int[]{w, h};
        }
        if ("VP8L".equals(chunk) && b.length >= 25) {
            if ((b[20] & 0xFF) != 0x2F) return null;
            int bits = (b[21] & 0xFF) | ((b[22] & 0xFF) << 8) | ((b[23] & 0xFF) << 16) | ((b[24] & 0xFF) << 24);
            int w = (bits & 0x3FFF) + 1;
            int h = ((bits >>> 14) & 0x3FFF) + 1;
            return new int[]{w, h};
        }
        if ("VP8X".equals(chunk) && b.length >= 30) {
            int w = 1 + ((b[24] & 0xFF) | ((b[25] & 0xFF) << 8) | ((b[26] & 0xFF) << 16));
            int h = 1 + ((b[27] & 0xFF) | ((b[28] & 0xFF) << 8) | ((b[29] & 0xFF) << 16));
            return new int[]{w, h};
        }
        return null;
    }

    private static ApiException invalid() {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid category fields");
    }

    private static ApiException conflict(ErrorCode code) {
        return new ApiException(HttpStatus.CONFLICT, code, "Category constraint failed");
    }
}
