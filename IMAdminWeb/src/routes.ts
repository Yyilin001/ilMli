import { useSyncExternalStore } from "react";

export const titles = {
  overview: "数据概览",
  monitoring: "服务监控",
  users: "用户管理",
  devices: "设备管理",
  disabled: "封禁管理",
  audit: "操作审计",
  cases: "调取工单",
  complianceAudit: "合规审计",
};
export type Section = keyof typeof titles;

function subscribe(onChange: () => void) {
  window.addEventListener("hashchange", onChange);
  return () => window.removeEventListener("hashchange", onChange);
}

export function useAdminRoute() {
  const hash = useSyncExternalStore(subscribe, () => location.hash);
  const [name, query] = hash.slice(1).split("?", 2);
  const section = Object.hasOwn(titles, name) ? (name as Section) : "overview";
  return { hash, section, params: new URLSearchParams(query) };
}

export function queryString(filters: Record<string, string | undefined>) {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(filters)) {
    if (value) params.set(key, value);
  }
  const query = params.toString();
  return query ? "?" + query : "";
}

export function navigate(section: Section, filters: Record<string, string> = {}) {
  location.hash = section + queryString(filters);
}
