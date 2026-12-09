import { bindings, defineConfig } from "cf/config";

export default defineConfig({
	worker: {
		name: "wetwicket",
		compatibilityDate: "2026-09-27",
		compatibilityFlags: [
			"nodejs_compat",
		],
		entrypoint: "./src/worker.ts",
		workersDev: false,
		previewUrls: false,
		domains: [
			"wetwicket.com",
			"www.wetwicket.com",
		],
		tailConsumers: [
			{
				worker: "crashyard",
			},
		],
		env: {
			DB: bindings.d1({
				name: "wetwicket",
				id: "d168ffb9-089f-439b-8fa8-f8b3eeec1d5b",
			}),
			CF_VERSION_METADATA: bindings.versionMetadata(),
		},
	},
});
