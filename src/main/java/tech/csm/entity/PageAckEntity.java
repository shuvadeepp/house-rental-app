package tech.csm.entity;

import java.time.LocalDateTime;

/** A resident tenant and whether they acknowledged the current version of a page. */
public record PageAckEntity(Integer userId, String name, String phone, String units, LocalDateTime acknowledgedAt) {
}
