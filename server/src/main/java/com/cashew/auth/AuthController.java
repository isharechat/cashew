package com.cashew.auth;

import com.cashew.common.SimpleSuccessResponse;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {

    private final AuthService authService;

    public AuthController(AuthService authService) {
        this.authService = authService;
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public AuthDtos.AuthRegisterResponse register(@Valid @RequestBody AuthDtos.RegisterRequest request) {
        return authService.register(request);
    }

    @PostMapping("/login")
    public AuthDtos.AuthTokenResponse login(@Valid @RequestBody AuthDtos.LoginRequest request) {
        return authService.login(request);
    }

    @PostMapping("/refresh")
    public AuthDtos.AuthTokenResponse refresh(@Valid @RequestBody AuthDtos.RefreshTokenRequest request) {
        return authService.refresh(request);
    }

    @PostMapping("/logout")
    public SimpleSuccessResponse logout(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody AuthDtos.LogoutRequest request
    ) {
        authService.logout(actor, request);
        return SimpleSuccessResponse.success();
    }

    @GetMapping("/me")
    public AuthDtos.UserProfileResponse me(@AuthenticationPrincipal AuthenticatedUser actor) {
        return authService.getCurrentUserProfile(actor);
    }

    @PostMapping("/change-password")
    public AuthDtos.ChangePasswordResponse changePassword(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody AuthDtos.ChangePasswordRequest request
    ) {
        return authService.changePassword(actor, request);
    }
}
