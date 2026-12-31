package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.ledger.LedgerDtos.BindLedgerAccountCommandRequest;
import com.cashew.ledger.LedgerDtos.LedgerBoundAccountCommandResponse;
import com.cashew.ledger.LedgerDtos.LedgerBoundAccountListResponse;
import com.cashew.ledger.LedgerDtos.UnbindLedgerAccountCommandRequest;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers/{ledgerId}/accounts")
public class LedgerAccountController {

    private final LedgerAccountService service;

    public LedgerAccountController(LedgerAccountService service) {
        this.service = service;
    }

    @GetMapping
    public LedgerBoundAccountListResponse list(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable UUID ledgerId
    ) {
        return service.listBoundAccounts(actor.user().id(), ledgerId);
    }

    @PostMapping
    public LedgerBoundAccountCommandResponse bind(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable UUID ledgerId,
            @Valid @RequestBody BindLedgerAccountCommandRequest req
    ) {
        return service.bind(actor.user().id(), ledgerId, req);
    }

    @PostMapping("/{accountId}/unbind")
    public LedgerBoundAccountCommandResponse unbind(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable UUID ledgerId,
            @PathVariable UUID accountId,
            @Valid @RequestBody UnbindLedgerAccountCommandRequest req
    ) {
        return service.unbind(actor.user().id(), ledgerId, accountId, req);
    }
}
