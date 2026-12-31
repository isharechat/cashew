package com.cashew.auth;

import com.cashew.meta.AppMeta;

public record AuthenticatedUser(
        UserRecord user,
        AppMeta appMeta
) {
}
