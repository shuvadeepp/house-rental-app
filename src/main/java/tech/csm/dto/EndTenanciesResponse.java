package tech.csm.dto;

import java.time.LocalDate;

/** What ending the due tenancies did: how many tenancies ended (their units went back to AVAILABLE). */
public record EndTenanciesResponse(LocalDate cutoff, int ended) {
}
