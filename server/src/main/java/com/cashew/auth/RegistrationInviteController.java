package com.cashew.auth;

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
@RequestMapping("/api/v1/admin/registration-invites")
public class RegistrationInviteController {

    private final RegistrationInviteService inviteService;

    public RegistrationInviteController(RegistrationInviteService inviteService) {
        this.inviteService = inviteService;
    }

    @GetMapping
    public AuthDtos.RegistrationInviteListResponse listInvites(
            @AuthenticationPrincipal AuthenticatedUser actor
    ) {
        return inviteService.listInvites(actor);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public AuthDtos.RegistrationInviteDto createInvite(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody(required = false) AuthDtos.CreateRegistrationInviteRequest request
    ) {
        return inviteService.createInvite(actor, request);
    }

    @PostMapping("/{invite_id}/revoke")
    public AuthDtos.RegistrationInviteDto revokeInvite(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("invite_id") UUID inviteId
    ) {
        return inviteService.revokeInvite(actor, inviteId);
    }
}
