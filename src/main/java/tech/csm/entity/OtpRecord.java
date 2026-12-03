package tech.csm.entity;

/** An unused, unexpired t_otp row. */
public record OtpRecord(Integer id, String codeHash, int attempts) {
}
