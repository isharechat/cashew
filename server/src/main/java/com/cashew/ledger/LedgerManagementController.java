package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.ledger.LedgerDtos.LedgerCommandResponse;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers")
public class LedgerManagementController {
    private static final String TYPES = "daily|travel|family|side_hustle|custom";
    private static final String COVERS = "cover_electric_blue|cover_ocean_wave|cover_sunset_glass";
    private final LedgerManagementService service;

    public LedgerManagementController(LedgerManagementService service) {
        this.service = service;
    }

    record Create(@JsonProperty("instance_id") @NotNull UUID instanceId,
                  @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
                  @JsonProperty("command_id") @NotNull UUID commandId,
                  @NotBlank @Size(max = 64) String name,
                  @JsonProperty("ledger_type") @NotNull @Pattern(regexp = TYPES) String type,
                  @JsonProperty("cover_key") @NotNull @Pattern(regexp = COVERS) String cover) {}

    record Update(@JsonProperty("command_id") @NotNull UUID commandId,
                  @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
                  @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
                  @JsonProperty("expected_ledger_version") @NotBlank String version,
                  @Size(min = 1, max = 64) String name,
                  @JsonProperty("ledger_type") @Pattern(regexp = TYPES) String type,
                  @JsonProperty("cover_key") @Pattern(regexp = COVERS) String cover) {}

    record Hide(@JsonProperty("command_id") @NotNull UUID commandId,
                @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
                @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
                @JsonProperty("expected_ledger_version") @NotBlank String version,
                @NotNull Boolean hidden) {}

    @PatchMapping("/{ledgerId}")
    public LedgerCommandResponse update(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
                                        @Valid @RequestBody Update req) {
        var base = new LedgerDtos.StandardLedgerCommandBase(req.commandId(), req.syncEpoch(), req.membershipEpoch(), req.version());
        return service.change(actor.user().id(), ledgerId, base, req, null);
    }

    @PostMapping("/{ledgerId}/hide")
    public LedgerCommandResponse hide(@AuthenticationPrincipal AuthenticatedUser actor, @PathVariable UUID ledgerId,
                                      @Valid @RequestBody Hide req) {
        var base = new LedgerDtos.StandardLedgerCommandBase(req.commandId(), req.syncEpoch(), req.membershipEpoch(), req.version());
        return service.change(actor.user().id(), ledgerId, base, null, req.hidden());
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerCommandResponse create(@AuthenticationPrincipal AuthenticatedUser actor, @Valid @RequestBody Create req) {
        return service.create(actor.user(), req);
    }
}
