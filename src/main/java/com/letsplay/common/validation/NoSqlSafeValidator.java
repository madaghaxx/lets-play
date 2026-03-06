package com.letsplay.common.validation;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

public class NoSqlSafeValidator implements ConstraintValidator<NoSqlSafe, String> {

    @Override
    public boolean isValid(String value, ConstraintValidatorContext context) {
        if (value == null) {
            return true;
        }
        return !value.contains("$") && value.indexOf('\0') < 0;
    }
}