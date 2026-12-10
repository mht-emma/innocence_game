import type { ButtonHTMLAttributes, ReactNode } from 'react';

type Variant = 'paper' | 'turquoise' | 'ghost' | 'level' | 'quiet';

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: Variant;
  size?: 'md' | 'lg';
  icon?: ReactNode;
  block?: boolean;
  loading?: boolean;
}

/** Bouton « pressable » : il a une épaisseur, s'enfonce au toucher. */
export function Button({ variant = 'paper', size = 'md', icon, block, loading, children, className = '', disabled, ...rest }: ButtonProps) {
  return (
    <button
      className={`btn btn--${variant} btn--${size} ${block ? 'btn--block' : ''} ${className}`}
      disabled={disabled || loading}
      aria-busy={loading || undefined}
      {...rest}
    >
      {icon && <span className="btn__icon" aria-hidden="true">{icon}</span>}
      <span>{children}</span>
    </button>
  );
}

export function IconButton({ label, children, className = '', ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { label: string }) {
  return (
    <button className={`icon-btn ${className}`} aria-label={label} title={label} {...rest}>
      {children}
    </button>
  );
}
