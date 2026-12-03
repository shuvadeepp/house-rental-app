package tech.csm.dto;

/** One option of a dropdown. {@code code} is the stable key the UI/logic can rely on. */
public record DropdownItem(Integer id, String code, String name) {
}
