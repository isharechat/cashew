package com.cashew.sync;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.ledger.CategoryMutationService.Result;
import com.cashew.ledger.LedgerDtos.CategoryDto;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import tools.jackson.databind.node.ObjectNode;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers/{ledger}/categories")
public class CategoryController {
    private final SyncPushService sync;

    public CategoryController(SyncPushService sync) {
        this.sync = sync;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public CategoryDto create(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledger,
                              @RequestBody ObjectNode body) {
        return apply(actor, ledger, null, "create", body).category();
    }

    @PatchMapping("/{id}")
    public CategoryDto update(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledger,
                              @PathVariable UUID id, @RequestBody ObjectNode body) {
        return apply(actor, ledger, id, "update", body).category();
    }

    @DeleteMapping("/{id}")
    public CategoryDto delete(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledger,
                              @PathVariable UUID id, @RequestBody ObjectNode body) {
        return apply(actor, ledger, id, "delete", body).category();
    }

    @PostMapping("/{id}/archive")
    public Result archive(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledger,
                          @PathVariable UUID id, @RequestBody ObjectNode body) {
        return apply(actor, ledger, id, "archive", body);
    }

    private Result apply(AuthenticatedUser actor, UUID ledger, UUID id, String operation, ObjectNode body) {
        try {
            UUID instance = UUID.fromString(take(body, "instance_id"));
            long syncEpoch = SyncHandshakeService.parseUint64(take(body, "sync_epoch"), "sync_epoch");
            String base = id == null ? null : take(body, "base_seq");
            if (id == null) id = UUID.fromString(take(body, "id"));
            var item = new SyncDtos.SyncMutationItem(UUID.fromString(take(body, "mutation_id")), "ledger", "category",
                    operation, id, ledger, base, take(body, "membership_epoch"), take(body, "content_epoch"),
                    null, null, null, body);
            return sync.categoryMutation(actor, instance, syncEpoch, item).result();
        } catch (IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid category request");
        }
    }

    private static String take(ObjectNode body, String key) {
        var value = body.remove(key);
        if (value == null || !value.isTextual() || value.asText().isBlank()) throw new IllegalArgumentException(key);
        return value.asText();
    }
}
