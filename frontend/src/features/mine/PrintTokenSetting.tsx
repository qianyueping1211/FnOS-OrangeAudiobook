import React, { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";
import apiClient from "../../core/api/client";
import { apiErrorMessage } from "../../core/api/errors";

interface PrintTokenStatus {
  configured: boolean;
  masked: string | null;
}

/** Administrator-only setting: token the mini program sends to the NAS print service. */
const PrintTokenSetting: React.FC<{ onSaved: () => void }> = ({ onSaved }) => {
  const { t } = useTranslation();
  const [status, setStatus] = useState<PrintTokenStatus | null>(null);
  const [loadError, setLoadError] = useState("");
  const [token, setToken] = useState("");
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    apiClient
      .get<PrintTokenStatus>("/api/system/print-token")
      .then((response) => setStatus(response.data))
      .catch((error) => setLoadError(apiErrorMessage(error, t("printService.loadFailed"))));
  }, [t]);

  const save = async (value: string) => {
    setSaving(true);
    try {
      const response = await apiClient.put<PrintTokenStatus>("/api/system/print-token", { token: value });
      setStatus(response.data);
      setLoadError("");
      setToken("");
      onSaved();
    } catch (error) {
      alert(apiErrorMessage(error, t("common.saveFailed")));
    } finally {
      setSaving(false);
    }
  };

  const handleSubmit = (event: React.FormEvent) => {
    event.preventDefault();
    if (token.trim()) void save(token.trim());
  };

  const handleClear = () => {
    if (window.confirm(t("printService.clearConfirm"))) void save("");
  };

  return (
    <div className="mt-6 pt-6 border-t border-slate-100 dark:border-slate-800 space-y-4">
      <div>
        <h2 className="text-xl font-bold dark:text-white mb-2">{t("printService.token")}</h2>
        <p className="text-sm text-slate-500 dark:text-slate-400">{t("printService.description")}</p>
      </div>
      <div className="flex flex-wrap items-center gap-3 text-sm">
        {loadError ? (
          <span className="text-red-600">{loadError}</span>
        ) : status === null ? (
          <span className="text-slate-400">{t("common.loading")}</span>
        ) : status.configured && status.masked ? (
          <>
            <code className="px-3 py-2 rounded-xl bg-slate-50 dark:bg-slate-800 text-slate-800 dark:text-slate-100 font-mono break-all">
              {status.masked}
            </code>
            <button
              type="button"
              onClick={handleClear}
              disabled={saving}
              className="font-bold text-red-600 hover:text-red-700 disabled:opacity-50"
            >
              {t("printService.clear")}
            </button>
          </>
        ) : (
          <span className="text-slate-500 dark:text-slate-400">{t("printService.notSet")}</span>
        )}
      </div>
      <form onSubmit={handleSubmit} className="flex flex-col sm:flex-row gap-3">
        <label className="flex-1 min-w-0">
          <span className="sr-only">{t("printService.token")}</span>
          <input
            type="text"
            value={token}
            onChange={(event) => setToken(event.target.value)}
            placeholder={t("printService.placeholder")}
            autoComplete="off"
            autoCapitalize="off"
            spellCheck={false}
            maxLength={512}
            className="w-full px-4 py-3 rounded-2xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-950 text-base text-slate-900 dark:text-white font-mono outline-none focus:border-primary-500 focus:ring-2 focus:ring-primary-500/20"
          />
        </label>
        <button
          type="submit"
          disabled={saving || !token.trim()}
          className="px-6 py-3 rounded-2xl bg-primary-600 text-white font-bold hover:bg-primary-700 disabled:opacity-50"
        >
          {saving ? t("common.saving") : t("common.save")}
        </button>
      </form>
    </div>
  );
};

export default PrintTokenSetting;
