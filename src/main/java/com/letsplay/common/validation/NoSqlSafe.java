package com.letsplay.common.validation;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;
import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

@Target({ElementType.FIELD, ElementType.PARAMETER})
@Retention(RetentionPolicy.RUNTIME)
@Constraint(validatedBy = NoSqlSafeValidator.class)
@Documented
public @interface NoSqlSafe {

    String message() default "contains unsafe characters";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};
}