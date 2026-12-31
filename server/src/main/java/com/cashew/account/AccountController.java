package com.cashew.account;

import com.cashew.auth.AuthenticatedUser;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/accounts")
public class AccountController {

    private final AccountService accountService;
    private final AccountAdjustmentAndSplitService adjustmentAndSplitService;

    public AccountController(
            AccountService accountService,
            AccountAdjustmentAndSplitService adjustmentAndSplitService
    ) {
        this.accountService = accountService;
        this.adjustmentAndSplitService = adjustmentAndSplitService;
    }

    @GetMapping
    public AccountDtos.AccountListResponse listAccounts(@AuthenticationPrincipal AuthenticatedUser actor) {
        return accountService.listAccounts(actor);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public AccountDtos.AccountDto createAccount(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody AccountDtos.CreateAccountRequest request
    ) {
        return accountService.createAccount(actor, request);
    }

    @PatchMapping("/{account_id}")
    public AccountDtos.AccountDto updateAccount(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountDtos.UpdateAccountRequest request
    ) {
        return accountService.updateAccount(actor, accountId, request);
    }

    @PostMapping("/{account_id}/archive")
    public AccountDtos.AccountDto archiveAccount(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountDtos.ArchiveEntityRequest request
    ) {
        return accountService.archiveAccount(actor, accountId, request);
    }

    @PostMapping("/{account_id}/unarchive")
    public AccountDtos.AccountDto unarchiveAccount(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountDtos.ArchiveEntityRequest request
    ) {
        return accountService.unarchiveAccount(actor, accountId, request);
    }

    @DeleteMapping("/{account_id}")
    public AccountDtos.AccountDto deleteAccount(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountDtos.OptimisticDeleteRequest request
    ) {
        return accountService.deleteAccount(actor, accountId, request);
    }

    @PostMapping("/{account_id}/credit-card-split")
    public AccountDtos.AccountDto confirmCreditCardSplit(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountAdjustmentAndSplitService.ConfirmCreditCardSplitRequest request
    ) {
        return adjustmentAndSplitService.confirmCreditCardSplit(actor, accountId, request);
    }

    @GetMapping("/{account_id}/adjustments")
    public AccountAdjustmentAndSplitService.AccountAdjustmentListResponse listAdjustments(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId
    ) {
        return adjustmentAndSplitService.listAdjustments(actor, accountId);
    }

    @PostMapping("/{account_id}/adjustments")
    @ResponseStatus(HttpStatus.CREATED)
    public AccountAdjustmentAndSplitService.AccountAdjustmentResponse createAdjustment(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @Valid @RequestBody AccountAdjustmentAndSplitService.CreateAccountAdjustmentRequest request
    ) {
        return adjustmentAndSplitService.createAdjustment(actor, accountId, request);
    }

    @DeleteMapping("/{account_id}/adjustments/{adjustment_id}")
    public AccountAdjustmentAndSplitService.AccountAdjustmentResponse deleteAdjustment(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("account_id") UUID accountId,
            @PathVariable("adjustment_id") UUID adjustmentId,
            @Valid @RequestBody AccountAdjustmentAndSplitService.DeleteAccountAdjustmentRequest request
    ) {
        return adjustmentAndSplitService.deleteAdjustment(actor, accountId, adjustmentId, request);
    }
}
