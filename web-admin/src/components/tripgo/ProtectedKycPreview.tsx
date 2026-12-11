import React, { useEffect, useState } from 'react';
import { fetchProtectedKycImageBlobUrl } from '../../services/api';

interface ProtectedKycPreviewProps {
  url?: string;
  alt: string;
  className?: string;
  onError?: () => void;
}

export const ProtectedKycPreview: React.FC<ProtectedKycPreviewProps> = ({
  url,
  alt,
  className = 'w-full max-h-64 object-contain bg-white',
  onError,
}) => {
  const [resolvedSrc, setResolvedSrc] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    let objectUrlToRevoke: string | null = null;
    setResolvedSrc(null);
    setFailed(false);
    if (!url || !url.trim()) {
      setLoading(false);
      return;
    }
    setLoading(true);
    fetchProtectedKycImageBlobUrl(url)
      .then((blobOrUrl) => {
        if (!active) {
          if (blobOrUrl && blobOrUrl.startsWith('blob:')) URL.revokeObjectURL(blobOrUrl);
          return;
        }
        if (!blobOrUrl) {
          setFailed(true);
          onError?.();
          return;
        }
        if (blobOrUrl.startsWith('blob:')) objectUrlToRevoke = blobOrUrl;
        setResolvedSrc(blobOrUrl);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
      if (objectUrlToRevoke) URL.revokeObjectURL(objectUrlToRevoke);
    };
  }, [url]);

  if (loading) {
    return (
      <div className="py-6 text-center text-[11px] font-semibold text-[#5A655A]">
        Memuat pratinjau dokumen terenkripsi...
      </div>
    );
  }
  if (failed || !resolvedSrc) {
    return null;
  }
  return (
    <img
      src={resolvedSrc}
      alt={alt}
      onError={() => {
        setFailed(true);
        onError?.();
      }}
      className={className}
    />
  );
};
