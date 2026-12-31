package com.cashew.sync;

import com.cashew.auth.AuthenticatedUser;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/sync")
public class SyncController {

    private final SyncHandshakeService handshakeService;
    private final SyncPushService pushService;
    private final SyncRoundPullService roundPullService;

    public SyncController(
            SyncHandshakeService handshakeService,
            SyncPushService pushService,
            SyncRoundPullService roundPullService
    ) {
        this.handshakeService = handshakeService;
        this.pushService = pushService;
        this.roundPullService = roundPullService;
    }

    @PostMapping("/handshake")
    public SyncDtos.SyncHandshakeResponse handshake(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SyncDtos.SyncHandshakeRequest request
    ) {
        return handshakeService.handshake(actor, request);
    }

    @PostMapping("/push")
    public SyncDtos.SyncPushResponse push(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SyncDtos.SyncPushRequest request
    ) {
        return pushService.push(actor, request);
    }

    @PostMapping("/rounds")
    @ResponseStatus(HttpStatus.CREATED)
    public SyncDtos.SyncRoundResponse openRound(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SyncDtos.OpenSyncRoundRequest request
    ) {
        return roundPullService.openRound(actor, request);
    }

    @PostMapping("/pull/user")
    public SyncDtos.SyncPullUserResponse pullUser(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SyncDtos.SyncPullUserRequest request
    ) {
        return roundPullService.pullUser(actor, request);
    }

    @PostMapping("/pull/ledger")
    public SyncDtos.SyncPullLedgerResponse pullLedger(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SyncDtos.SyncPullLedgerRequest request
    ) {
        return roundPullService.pullLedger(actor, request);
    }
}
