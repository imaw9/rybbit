import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, it, vi } from "vitest";

import Page from "./page";

const useConfigs = vi.hoisted(() => vi.fn());
vi.mock("@/lib/configs", () => ({ useConfigs }));
vi.mock("next-intl", () => ({ useExtracted: () => (message: string) => message }));
vi.mock("next/navigation", () => ({ useSearchParams: () => new URLSearchParams() }));
vi.mock("@/lib/auth", () => ({ authClient: {} }));
vi.mock("@/lib/userStore", () => ({ userStore: {} }));
vi.mock("@/hooks/useSetPageTitle", () => ({ useSetPageTitle: () => {} }));
vi.mock("@/components/RybbitLogo", () => ({ RybbitTextLogo: () => null }));
vi.mock("@/components/SpinningGlobe", () => ({ SpinningGlobe: () => null }));
vi.mock("@/components/auth/SocialButtons", () => ({ SocialButtons: () => null, useOidcSignInError: () => null }));

afterEach(cleanup);

it.each([
  { state: "loading", configs: undefined, isLoading: true, visible: false },
  { state: "unavailable", configs: undefined, isLoading: false, visible: false },
  { state: "disabled", configs: { disableSignup: true }, isLoading: false, visible: false },
  { state: "enabled", configs: { disableSignup: false }, isLoading: false, visible: true },
])("shows the signup link only when registration is enabled ($state)", ({ configs, isLoading, visible }) => {
  useConfigs.mockReturnValue({ configs, isLoading });
  render(<Page />);
  const link = screen.queryByRole("link", { name: "Sign up" });
  expect(link?.getAttribute("href") ?? null).toBe(visible ? "/signup" : null);
});
