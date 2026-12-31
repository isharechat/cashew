package com.cashew.transaction;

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
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
public class TransactionController {

    private final TransactionService transactionService;

    public TransactionController(TransactionService transactionService) {
        this.transactionService = transactionService;
    }

    @GetMapping("/api/v1/ledgers/{ledger_id}/transactions")
    public TransactionDtos.TransactionListResponse listLedgerTransactions(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId,
            @RequestParam(value = "limit", required = false) Integer limit,
            @RequestParam(value = "offset", required = false) Integer offset
    ) {
        return transactionService.listLedgerTransactions(actor, ledgerId, limit, offset);
    }

    @PostMapping("/api/v1/transactions")
    @ResponseStatus(HttpStatus.CREATED)
    public TransactionDtos.TransactionMutationResponse createTransaction(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody TransactionDtos.CreateTransactionRequest request
    ) {
        return transactionService.createTransaction(actor, request);
    }

    @PatchMapping("/api/v1/transactions/{transaction_id}")
    public TransactionDtos.TransactionMutationResponse updateTransaction(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("transaction_id") UUID transactionId,
            @Valid @RequestBody TransactionDtos.UpdateTransactionRequest request
    ) {
        return transactionService.updateTransaction(actor, transactionId, request);
    }

    @DeleteMapping("/api/v1/transactions/{transaction_id}")
    public TransactionDtos.TransactionMutationResponse deleteTransaction(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("transaction_id") UUID transactionId,
            @Valid @RequestBody TransactionDtos.DeleteTransactionRequest request
    ) {
        return transactionService.deleteTransaction(actor, transactionId, request);
    }
}
