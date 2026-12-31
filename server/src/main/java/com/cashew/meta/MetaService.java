package com.cashew.meta;

import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.config.CashewProperties;
import org.springframework.stereotype.Service;

@Service
public class MetaService {

    private final AppMetaRepository appMetaRepository;
    private final CashewProperties properties;

    public MetaService(AppMetaRepository appMetaRepository, CashewProperties properties) {
        this.appMetaRepository = appMetaRepository;
        this.properties = properties;
    }

    public MetaResponse getMeta() {
        AppMeta meta = appMetaRepository.getMeta();
        return new MetaResponse(
                meta.instanceId(),
                properties.protocolVersion(),
                properties.minimumClientVersion(),
                Uint64Strings.format(meta.syncEpoch()),
                "ok",
                TimeFormatters.BIZ_TIMEZONE_ID,
                TimeFormatters.CURRENCY_CODE,
                properties.auth().openRegistration()
        );
    }
}
