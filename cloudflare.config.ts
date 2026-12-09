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
			// Astro's session store. The adapter adds SESSION with no id when it's missing; pinned to the namespace
			// Wrangler provisioned for it, so a cf deploy can't create another.
			SESSION: bindings.kv({ id: "59ac7eafb441408395a77e54ccfcceae" }),
		},
	},
});
