// OpenSpeedTest server: a browser speed test between a device at home and the router.
import { type ReactElement, useEffect, useState } from 'react';
import { z } from 'zod';
import { CardHeading } from '@/components/card-heading';
import { LoadError } from '@/components/page-states';
import { Alert, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { useLoad } from '@/hooks/use-load';
import { call } from '@/lib/ubus';
import { errorMessage } from '@/lib/utils';

const statusSchema = z.object({ installed: z.boolean(), busy: z.boolean(), error: z.string() });

const load = (): Promise<z.output<typeof statusSchema>> =>
  call('milkflint.diagnostics', 'openspeedtest', {}, statusSchema);

export function OpenSpeedTestCard(): ReactElement {
  const { data, error, reload } = useLoad(load);
  const [failed, setFailed] = useState<string>();
  const url = `http://${window.location.hostname}:8888`;

  useEffect(() => {
    if (data?.busy !== true) return;
    const timer = window.setTimeout(reload, 3000);
    return () => window.clearTimeout(timer);
  }, [data, reload]);

  const run = async (method: 'openspeedtest_install' | 'openspeedtest_remove'): Promise<void> => {
    setFailed(undefined);
    try {
      await call('milkflint.diagnostics', method, {}, statusSchema);
    } catch (err) {
      setFailed(errorMessage(err));
    }
    reload();
  };

  const problem = failed ?? data?.error ?? '';
  return (
    <Card>
      <CardHeading
        title="OpenSpeedTest server"
        description="A speed test in the browser, between a device at home and the router."
      />
      <CardContent className="flex flex-col gap-4 text-sm">
        {error !== undefined && <LoadError error={error} retry={reload} />}
        {problem !== '' && (
          <Alert variant="destructive">
            <AlertTitle>That did not work</AlertTitle>
            <AlertDescription>{problem}</AlertDescription>
          </Alert>
        )}
        {data?.installed === true && !data.busy && (
          <>
            <ol className="list-decimal space-y-1 pl-5">
              <li>Connect a phone or computer to your home network.</li>
              <li>
                Open{' '}
                <a className="underline" href={url} target="_blank" rel="noreferrer">
                  {url}
                </a>
              </li>
              <li>Press Start. It tests download, upload and ping.</li>
            </ol>
            <p className="text-muted-foreground">
              On a very fast connection, the limit can be the router’s processor, not your cable or Wi-Fi.
            </p>
          </>
        )}
        {data !== undefined && (
          <div className="flex flex-wrap items-center gap-3">
            <Button
              variant={data.installed ? 'outline' : 'default'}
              disabled={data.busy}
              onClick={() => void run(data.installed ? 'openspeedtest_remove' : 'openspeedtest_install')}
            >
              {data.busy ? 'Working…' : data.installed ? 'Remove' : 'Install OpenSpeedTest'}
            </Button>
            {!data.installed && (
              <p className="text-muted-foreground">Needs the internet. Install it again after a firmware upgrade.</p>
            )}
          </div>
        )}
      </CardContent>
    </Card>
  );
}
