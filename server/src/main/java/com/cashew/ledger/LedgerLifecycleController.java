package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.ledger.LedgerDtos.StandardLedgerCommandBase;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers/{ledgerId}")
public class LedgerLifecycleController {
    private final LedgerLifecycleService service;
    private final LedgerCommandsService commandsService;

    public LedgerLifecycleController(LedgerLifecycleService service, LedgerCommandsService commandsService) {
        this.service = service;
        this.commandsService = commandsService;
    }

    @PostMapping("/leave")
    public Object leave(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
                        @Valid @RequestBody StandardLedgerCommandBase request) {
        return service.exit(actor.user().id(), ledgerId, actor.user().id(), request, null, true);
    }

    @PostMapping("/members/{target}/remove")
    public Object remove(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
                         @PathVariable UUID target, @Valid @RequestBody StandardLedgerCommandBase request) {
        return service.exit(actor.user().id(), ledgerId, target, request, null, false);
    }

    public record TransferRequest(@JsonProperty("command_id") @NotNull UUID commandId,
                                  @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
                                  @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
                                  @JsonProperty("expected_ledger_version") @NotBlank String version,
                                  @JsonProperty("new_owner_user_id") @NotNull UUID newOwner) {}

    @PostMapping("/transfer-ownership")
    public LedgerDtos.LedgerCommandResponse transfer(@AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable UUID ledgerId, @Valid @RequestBody TransferRequest req) {
        var base = new StandardLedgerCommandBase(req.commandId(), req.syncEpoch(), req.membershipEpoch(), req.version());
        return service.transfer(actor.user().id(), ledgerId, req.newOwner(), base);
    }

    public record DeleteRequest(@JsonProperty("command_id") @NotNull UUID commandId,
                                @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
                                @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
                                @JsonProperty("expected_ledger_version") @NotBlank String version,
                                @JsonProperty("content_epoch") @NotBlank String contentEpoch) {}

    @PostMapping("/delete/preview")
    public LedgerCommandsService.DeleteLedgerPreviewResponse previewDelete(
            @AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId) {
        return commandsService.previewDelete(actor.user().id(), ledgerId);
    }

    @PostMapping("/delete")
    public Object delete(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
                         @Valid @RequestBody DeleteRequest req) {
        var base = new StandardLedgerCommandBase(req.commandId(), req.syncEpoch(), req.membershipEpoch(), req.version());
        return service.exit(actor.user().id(), ledgerId, null, base, req.contentEpoch(), false);
    }

    @PostMapping("/clear-transactions/preview")
    public LedgerCommandsService.ClearLedgerPreviewResponse previewClear(
            @AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId) {
        return commandsService.previewClear(actor.user().id(), ledgerId);
    }

    @PostMapping("/clear-transactions")
    public LedgerCommandsService.ClearLedgerCommandResponse clearTransactions(
            @AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
            @Valid @RequestBody DeleteRequest req) {
        return commandsService.clearTransactions(
                actor.user().id(), ledgerId, req.commandId(), req.syncEpoch(),
                req.membershipEpoch(), req.version(), req.contentEpoch());
    }

    @PostMapping("/migrate/preview")
    public LedgerCommandsService.MigrateLedgerPreviewResponse previewMigrate(
            @AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
            @Valid @RequestBody LedgerCommandsService.MigrateLedgerPreviewRequest req) {
        return commandsService.previewMigrate(actor.user().id(), ledgerId, req.targetLedgerId());
    }

    @PostMapping("/migrate")
    public LedgerCommandsService.MigrateLedgerCommandResponse migrate(
            @AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
            @Valid @RequestBody LedgerCommandsService.MigrateLedgerCommandRequest req) {
        return commandsService.migrateLedger(actor.user().id(), ledgerId, req);
    }
}
