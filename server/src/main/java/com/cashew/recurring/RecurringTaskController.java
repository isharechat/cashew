package com.cashew.recurring;

import com.cashew.auth.AuthenticatedUser;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/recurring-tasks")
public class RecurringTaskController {

    private final RecurringTaskService service;

    public RecurringTaskController(RecurringTaskService service) {
        this.service = service;
    }

    @GetMapping
    public RecurringTaskService.RecurringTaskListResponse list(@AuthenticationPrincipal AuthenticatedUser actor) {
        return service.list(actor);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public RecurringTaskService.RecurringTaskDto create(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @Valid @RequestBody RecurringTaskService.CreateRecurringTaskRequest req
    ) {
        return service.create(actor, req);
    }

    @PatchMapping("/{recurring_task_id}")
    public RecurringTaskService.RecurringTaskDto update(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("recurring_task_id") UUID taskId,
            @Valid @RequestBody RecurringTaskService.UpdateRecurringTaskRequest req
    ) {
        return service.update(actor, taskId, req);
    }

    @PostMapping("/{recurring_task_id}/pause")
    public RecurringTaskService.RecurringTaskDto pause(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("recurring_task_id") UUID taskId,
            @Valid @RequestBody RecurringTaskService.StateChangeRequest req
    ) {
        return service.pause(actor, taskId, req);
    }

    @PostMapping("/{recurring_task_id}/resume")
    public RecurringTaskService.RecurringTaskDto resume(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("recurring_task_id") UUID taskId,
            @Valid @RequestBody RecurringTaskService.StateChangeRequest req
    ) {
        return service.resume(actor, taskId, req);
    }

    @DeleteMapping("/{recurring_task_id}")
    public RecurringTaskService.RecurringTaskDto delete(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("recurring_task_id") UUID taskId,
            @Valid @RequestBody RecurringTaskService.StateChangeRequest req
    ) {
        return service.delete(actor, taskId, req);
    }
}
