package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/ledgers")
public class LedgerInviteController {

    private final LedgerInviteService ledgerInviteService;

    public LedgerInviteController(LedgerInviteService ledgerInviteService) {
        this.ledgerInviteService = ledgerInviteService;
    }

    @GetMapping("/{ledger_id}/invites")
    public LedgerDtos.LedgerInviteListResponse listInvites(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId
    ) {
        return ledgerInviteService.listInvites(actor, ledgerId);
    }

    @PostMapping("/{ledger_id}/invites")
    @ResponseStatus(HttpStatus.CREATED)
    public LedgerDtos.LedgerInviteCommandResponse createInvite(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId,
            @Valid @RequestBody LedgerDtos.CreateLedgerInviteCommandRequest request
    ) {
        return ledgerInviteService.createInvite(actor, ledgerId, request);
    }

    @PostMapping("/{ledger_id}/invites/{invite_id}/revoke")
    public LedgerDtos.LedgerInviteCommandResponse revokeInvite(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId,
            @PathVariable("invite_id") UUID inviteId,
            @Valid @RequestBody LedgerDtos.StandardLedgerCommandBase request
    ) {
        return ledgerInviteService.revokeInvite(actor, ledgerId, inviteId, request);
    }

    @PostMapping("/join")
    public LedgerDtos.LedgerCommandResponse joinLedger(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody LedgerDtos.JoinLedgerCommandRequest request
    ) {
        return ledgerInviteService.joinLedger(actor, request);
    }
}
