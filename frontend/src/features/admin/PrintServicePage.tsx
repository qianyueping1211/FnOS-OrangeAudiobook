import React, { useEffect, useState } from 'react';
import { useTranslation } from 'react-i18next';
import { CheckCircle2, KeyRound, Printer, Trash2 } from 'lucide-react';
import apiClient from '../../core/api/client';
import { apiErrorMessage } from '../../core/api/errors';

interface PrintTokenStatus {
  configured: boolean;
  masked: string | null;
}

const PrintServicePage: React.FC = () => {
  const { t } = useTranslation();
  const [status, setStatus] = useState<PrintTokenStatus | null>(null);
  const [loadError, setLoadError] = useState('');
  const [token, setToken] = useState('');
  const [saving, setSaving] = useState(false);
  const [saved, setSaved] = useState(false);

  useEffect(() => {
    apiClient.get<PrintTokenStatus>('/api/system/print-token')
      .then((response) => setStatus(response.data))
      .catch((error) => setLoadError(apiErrorMessage(error, t('printService.loadFailed'))));
  }, [t]);

  const save = async (value: string) => {
    setSaving(true);
    try {
      const response = await apiClient.put<PrintTokenStatus>('/api/system/print-token', { token: value });
      setStatus(response.data);
      setLoadError('');
      setToken('');
      setSaved(true);
      window.setTimeout(() => setSaved(false), 1800);
    } catch (error) {
      alert(apiErrorMessage(error, t('common.saveFailed')));
    } finally {
      setSaving(false);
    }
  };

  const handleSave = (event: React.FormEvent) => {
    event.preventDefault();
    if (!token.trim()) return;
    void save(token.trim());
  };

  const handleClear = () => {
    if (!window.confirm(t('printService.clearConfirm'))) return;
    void save('');
  };

  return (
    <div className="reader-page flex-1 min-h-full flex flex-col animate-in fade-in duration-500">
      <div className="flex-1 space-y-6 max-w-3xl w-full mx-auto">
        <div className="flex items-center justify-between gap-4">
          <div>
            <h1 className="text-2xl md:text-3xl font-bold text-slate-900 dark:text-white flex items-center gap-3">
              <Printer className="text-primary-600" />
              {t('printService.title')}
            </h1>
            <p className="text-sm md:text-base text-slate-500 dark:text-slate-400 mt-1">
              {t('printService.subtitle')}
            </p>
          </div>
          {saved && (
            <span className="text-sm text-green-600 font-bold flex items-center gap-1">
              <CheckCircle2 size={14} />
              {t('common.saved')}
            </span>
          )}
        </div>

        <section className="bg-white dark:bg-slate-900 rounded-3xl p-5 md:p-6 border border-slate-100 dark:border-slate-800 shadow-sm space-y-5">
          <h2 className="text-xl font-bold dark:text-white flex items-center gap-2">
            <KeyRound size={20} className="text-primary-600" />
            {t('printService.token')}
          </h2>

          <div>
            <div className="text-sm font-medium text-slate-500 dark:text-slate-400 mb-2">
              {t('printService.current')}
            </div>
            {loadError ? (
              <div className="text-sm text-red-600">{loadError}</div>
            ) : status === null ? (
              <div className="text-sm text-slate-400">{t('common.loading')}</div>
            ) : status.configured && status.masked ? (
              <div className="flex flex-wrap items-center gap-3">
                <code className="px-3 py-2 rounded-xl bg-slate-50 dark:bg-slate-800 text-slate-800 dark:text-slate-100 font-mono text-sm break-all">
                  {status.masked}
                </code>
                <button
                  type="button"
                  onClick={handleClear}
                  disabled={saving}
                  className="inline-flex items-center gap-1 text-sm font-bold text-red-600 hover:text-red-700 disabled:opacity-50"
                >
                  <Trash2 size={14} />
                  {t('printService.clear')}
                </button>
              </div>
            ) : (
              <div className="text-sm text-slate-500 dark:text-slate-400">{t('printService.notSet')}</div>
            )}
          </div>

          <form onSubmit={handleSave} className="space-y-3">
            <label htmlFor="print-service-token" className="block text-sm font-medium text-slate-500 dark:text-slate-400">
              {status?.configured ? t('printService.replace') : t('printService.enter')}
            </label>
            <div className="flex flex-col sm:flex-row gap-3">
              <input
                id="print-service-token"
                type="text"
                value={token}
                onChange={(event) => setToken(event.target.value)}
                placeholder={t('printService.placeholder')}
                autoComplete="off"
                autoCapitalize="off"
                spellCheck={false}
                maxLength={512}
                className="flex-1 min-w-0 px-4 py-3 rounded-2xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-950 text-base text-slate-900 dark:text-white font-mono focus:outline-none focus:ring-2 focus:ring-primary-500"
              />
              <button
                type="submit"
                disabled={saving || !token.trim()}
                className="px-6 py-3 rounded-2xl bg-primary-600 text-white font-bold hover:bg-primary-700 disabled:opacity-50"
              >
                {saving ? t('common.saving') : t('common.save')}
              </button>
            </div>
            <p className="text-xs text-slate-400">{t('printService.hint')}</p>
          </form>
        </section>
      </div>
    </div>
  );
};

export default PrintServicePage;
