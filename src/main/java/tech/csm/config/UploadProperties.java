package tech.csm.config;

import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Binds app.upload.* : where uploaded images live and what is accepted. */
@ConfigurationProperties(prefix = "app.upload")
public record UploadProperties(String dir, long maxFileSizeBytes, List<String> allowedTypes) {
}
