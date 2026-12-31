package com.cashew.csv;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1")
public class CsvController {

    private final CsvService csvService;

    public CsvController(CsvService csvService) {
        this.csvService = csvService;
    }

    @PostMapping(value = "/ledgers/{ledger_id}/csv/precheck", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public CsvService.CsvPrecheckResponse precheckLedger(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId,
            @RequestPart("file") MultipartFile file
    ) {
        return csvService.precheckLedger(actor, ledgerId, readUtf8(file));
    }

    @PostMapping(value = "/ledgers/{ledger_id}/csv/import", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public CsvService.CsvImportResponse importLedger(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId,
            @RequestPart("file") MultipartFile file,
            @RequestParam("command_id") UUID commandId,
            @RequestParam("instance_id") UUID instanceId,
            @RequestParam("sync_epoch") String syncEpoch,
            @RequestParam("membership_epoch") String membershipEpoch,
            @RequestParam("expected_ledger_version") String expectedLedgerVersion,
            @RequestParam("content_epoch") String contentEpoch,
            @RequestParam(value = "confirm_unkeyed_fingerprint", defaultValue = "false") boolean confirmUnkeyed,
            @RequestParam(value = "opening_date_adjustments_json", required = false) String openingAdjustmentsJson,
            @RequestParam("preview_id") String previewId
    ) {
        return csvService.importLedger(
                actor, ledgerId, readUtf8(file), commandId, instanceId, syncEpoch,
                membershipEpoch, expectedLedgerVersion, contentEpoch, confirmUnkeyed, openingAdjustmentsJson, previewId);
    }

    @GetMapping(value = "/ledgers/{ledger_id}/csv/export", produces = "text/csv; charset=utf-8")
    public ResponseEntity<String> exportLedger(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @PathVariable("ledger_id") UUID ledgerId
    ) {
        String csv = csvService.exportLedgerCsv(actor, ledgerId);
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"ledger-" + ledgerId + ".csv\"")
                .contentType(MediaType.parseMediaType("text/csv; charset=utf-8"))
                .body(csv);
    }

    @PostMapping(value = "/personal/transfers/csv/precheck", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public CsvService.CsvPrecheckResponse precheckPersonalTransfers(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @RequestPart("file") MultipartFile file
    ) {
        return csvService.precheckPersonalTransfers(actor, readUtf8(file));
    }

    @PostMapping(value = "/personal/transfers/csv/import", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public CsvService.CsvImportResponse importPersonalTransfers(
            @AuthenticationPrincipal AuthenticatedUser actor,
            @RequestPart("file") MultipartFile file,
            @RequestParam("command_id") UUID commandId,
            @RequestParam("instance_id") UUID instanceId,
            @RequestParam("sync_epoch") String syncEpoch,
            @RequestParam(value = "confirm_unkeyed_fingerprint", defaultValue = "false") boolean confirmUnkeyed,
            @RequestParam(value = "opening_date_adjustments_json", required = false) String openingAdjustmentsJson,
            @RequestParam("preview_id") String previewId
    ) {
        return csvService.importPersonalTransfers(
                actor, readUtf8(file), commandId, instanceId, syncEpoch, confirmUnkeyed, openingAdjustmentsJson, previewId);
    }

    @GetMapping(value = "/personal/transfers/csv/export", produces = "text/csv; charset=utf-8")
    public ResponseEntity<String> exportPersonalTransfers(
            @AuthenticationPrincipal AuthenticatedUser actor
    ) {
        String csv = csvService.exportPersonalTransfersCsv(actor);
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"personal-transfers.csv\"")
                .contentType(MediaType.parseMediaType("text/csv; charset=utf-8"))
                .body(csv);
    }

    private static String readUtf8(MultipartFile file) {
        try {
            byte[] bytes = file.getBytes();
            return StandardCharsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT)
                    .decode(ByteBuffer.wrap(bytes))
                    .toString();
        } catch (CharacterCodingException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CSV_SYNTAX_ERROR,
                    "CSV file must be valid UTF-8 encoded text");
        } catch (IOException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CSV_SYNTAX_ERROR, "Failed to read CSV upload");
        }
    }
}
