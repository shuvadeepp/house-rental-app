package tech.csm.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;

/** Swagger UI metadata and the "Authorize" button for the JWT. */
@Configuration
public class OpenApiConfig {

	private static final String SCHEME = "bearerAuth";

	@Bean
	public OpenAPI openApi() {
		return new OpenAPI()
				.info(new Info().title("House Rental Management API").version("1.0")
						.description("REST API for the house rental system. Every database operation is a stored procedure."))
				.addSecurityItem(new SecurityRequirement().addList(SCHEME))
				.components(new Components().addSecuritySchemes(SCHEME,
						new SecurityScheme().name(SCHEME).type(SecurityScheme.Type.HTTP).scheme("bearer")
								.bearerFormat("JWT")));
	}
}
