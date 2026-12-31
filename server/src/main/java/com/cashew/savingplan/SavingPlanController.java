package com.cashew.savingplan;

import com.cashew.auth.AuthenticatedUser;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/saving-plans")
public class SavingPlanController {

    private final SavingPlanService service;

    public SavingPlanController(SavingPlanService service) {
        this.service = service;
    }

    @GetMapping
    public SavingPlanService.SavingPlanListResponse list(@AuthenticationPrincipal AuthenticatedUser actor) {
        return service.list(actor);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public SavingPlanService.SavingPlanDto create(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody SavingPlanService.CreateSavingPlanRequest req
    ) {
        return service.create(actor, req);
    }

    @PatchMapping("/{saving_plan_id}")
    public SavingPlanService.SavingPlanDto update(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("saving_plan_id") UUID planId,
            @Valid @RequestBody SavingPlanService.UpdateSavingPlanRequest req
    ) {
        return service.update(actor, planId, req);
    }

    @PostMapping("/{saving_plan_id}/archive")
    public SavingPlanService.SavingPlanDto archive(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("saving_plan_id") UUID planId,
            @Valid @RequestBody SavingPlanService.ArchiveOrDeleteRequest req
    ) {
        return service.archive(actor, planId, req);
    }

    @DeleteMapping("/{saving_plan_id}")
    public SavingPlanService.SavingPlanDto delete(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("saving_plan_id") UUID planId,
            @Valid @RequestBody SavingPlanService.ArchiveOrDeleteRequest req
    ) {
        return service.delete(actor, planId, req);
    }
}
