package tech.csm.entity;

import java.time.LocalDateTime;

/** An m_setting key/value row. */
public record Setting(Integer id, String key, String value, String description, LocalDateTime updatedAt) {
}
