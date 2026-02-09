import React, { useState, useRef, useEffect } from 'react'

/**
 * 自定义下拉框：弹出列表可完全按主题样式（原生 select 的弹出层无法用 CSS 修改）
 * API 与原生 select 一致：value + onChange({ target: { value } }) + options
 */
export function CustomSelect({
  value,
  onChange,
  options = [],
  disabled = false,
  placeholder = '请选择',
  className = '',
  'aria-label': ariaLabel,
}) {
  const [open, setOpen] = useState(false)
  const wrapperRef = useRef(null)

  const selected = options.find((o) => o.value === value)
  const displayLabel = selected ? selected.label : placeholder

  useEffect(() => {
    if (!open) return
    const onDocClick = (e) => {
      if (wrapperRef.current && !wrapperRef.current.contains(e.target)) {
        setOpen(false)
      }
    }
    document.addEventListener('mousedown', onDocClick)
    return () => document.removeEventListener('mousedown', onDocClick)
  }, [open])

  const handleSelect = (option) => {
    onChange({ target: { value: option.value } })
    setOpen(false)
  }

  return (
    <div
      ref={wrapperRef}
      className={`custom-select ${open ? 'custom-select-open' : ''} ${className}`.trim()}
      aria-expanded={open}
      aria-haspopup="listbox"
      aria-label={ariaLabel}
    >
      <button
        type="button"
        className="custom-select-trigger"
        onClick={() => !disabled && setOpen((o) => !o)}
        disabled={disabled}
        aria-label={ariaLabel}
      >
        <span className="custom-select-value">{displayLabel}</span>
        <span className="custom-select-arrow" aria-hidden>▼</span>
      </button>
      {open && (
        <div
          className="custom-select-dropdown"
          role="listbox"
          aria-activedescendant={value ? `option-${value}` : undefined}
        >
          {options.length === 0 ? (
            <div className="custom-select-option custom-select-option-empty">暂无选项</div>
          ) : (
            options.map((opt) => (
              <button
                key={opt.value}
                type="button"
                role="option"
                id={value === opt.value ? `option-${opt.value}` : undefined}
                aria-selected={value === opt.value}
                className={`custom-select-option ${value === opt.value ? 'custom-select-option-selected' : ''}`}
                onClick={() => handleSelect(opt)}
              >
                {opt.label}
              </button>
            ))
          )}
        </div>
      )}
    </div>
  )
}
