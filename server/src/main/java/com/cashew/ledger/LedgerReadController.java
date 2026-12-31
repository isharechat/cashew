package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers")
public class LedgerReadController {

    private final LedgerReadService ledgerReadService;

    public LedgerReadController(LedgerReadService ledgerReadService) {
        this.ledgerReadService = ledgerReadService;
    }

    @GetMapping
    public LedgerDtos.LedgerListResponse listLedgers(@AuthenticationPrincipal AuthenticatedUser actor) {
        return ledgerReadService.listUserLedgers(actor);
    }

    @GetMapping("/{ledger_id}/categories")
    public LedgerDtos.CategoryListResponse listLedgerCategories(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId
    ) {
        return ledgerReadService.listLedgerCategories(actor, ledgerId);
    }

    @GetMapping("/{ledger_id}/members")
    public LedgerDtos.LedgerMemberListResponse listLedgerMembers(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId
    ) {
        return ledgerReadService.listLedgerMembers(actor, ledgerId);
    }
}
