package tech.csm.constants;

/** Fixed ids/codes of m_role. These rows are referenced by business logic. */
public final class RoleCode {

	public static final String OWNER = "OWNER";
	public static final String ADMIN = "ADMIN";
	public static final String TENANT = "TENANT";

	public static final int OWNER_ID = 1;
	public static final int ADMIN_ID = 2;
	public static final int TENANT_ID = 3;

	private RoleCode() {
	}
}
