// ZSSRichTextEditor bridge script.
//
// Injected as a WKUserScript into an isolated content world, so nothing in the edited
// HTML can see `zss` or post messages to the native side. The DOM is shared between
// worlds, so this script still edits the page normally.
//
// Native -> JS: WebPage.callJavaScript("return zss.someFunction(arg)", arguments: [...]).
// JS -> native: window.webkit.messageHandlers.zss.postMessage({ type: ..., ... }).
(() => {
    'use strict';

    const editor = document.getElementById('zss-editor');
    const post = (message) => window.webkit.messageHandlers.zss.postMessage(message);

    const BLOCK_TAGS = new Set([
        'ADDRESS', 'ARTICLE', 'ASIDE', 'AUDIO', 'BLOCKQUOTE', 'DD', 'DETAILS', 'DIV', 'DL', 'DT',
        'FIELDSET', 'FIGCAPTION', 'FIGURE', 'FOOTER', 'FORM', 'H1', 'H2', 'H3', 'H4', 'H5', 'H6',
        'HEADER', 'HR', 'LI', 'MAIN', 'NAV', 'OL', 'P', 'PRE', 'SECTION', 'SUMMARY', 'TABLE',
        'TBODY', 'TD', 'TFOOT', 'TH', 'THEAD', 'TR', 'UL', 'VIDEO',
    ]);

    let savedRange = null;
    let generation = 0;
    let selectedImage = null;
    let lastStateJSON = '';
    let stateTimer = 0;
    let contentTimer = 0;

    // MARK: - Selection

    function rangeInEditor() {
        const selection = window.getSelection();
        if (!selection || selection.rangeCount === 0) { return null; }
        const range = selection.getRangeAt(0);
        return editor.contains(range.commonAncestorContainer) ? range : null;
    }

    function saveSelection() {
        const range = rangeInEditor();
        if (range) { savedRange = range.cloneRange(); }
    }

    function placeCaretAtEnd() {
        const range = document.createRange();
        range.selectNodeContents(editor);
        range.collapse(false);
        const selection = window.getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
    }

    // Native UI (sheets, menus, color pickers) can take focus away from the web view.
    // Put the selection back where the user left it before running a command.
    function restoreSelection() {
        if (document.activeElement !== editor) { editor.focus({ preventScroll: true }); }
        const selection = window.getSelection();
        if (savedRange && editor.contains(savedRange.commonAncestorContainer)) {
            selection.removeAllRanges();
            selection.addRange(savedRange);
        } else if (!rangeInEditor()) {
            placeCaretAtEnd();
        }
    }

    function elementAtSelection() {
        const range = rangeInEditor();
        if (!range) { return null; }
        const node = range.startContainer;
        const element = node.nodeType === Node.ELEMENT_NODE ? node : node.parentElement;
        return element && editor.contains(element) ? element : null;
    }

    function anchorAtSelection() {
        const anchor = elementAtSelection()?.closest('a');
        return anchor && editor.contains(anchor) ? anchor : null;
    }

    // MARK: - Change notifications

    // String slicing that never splits a surrogate pair. A lone surrogate makes the message
    // invalid JSON on the native side, and WebKit would drop it.
    function head(text, max) {
        if (text.length <= max) { return text; }
        const end = /[\uD800-\uDBFF]/.test(text[max - 1]) ? max - 1 : max;
        return text.slice(0, end);
    }

    function tail(text, max) {
        if (text.length <= max) { return text; }
        const start = /[\uDC00-\uDFFF]/.test(text[text.length - max]) ? text.length - max + 1 : text.length - max;
        return text.slice(start);
    }

    // WebKit leaves a lone <br> (or <p><br></p>) behind after deleting everything, so :empty is not enough.
    function isEditorEmpty(root) {
        return root.textContent.length === 0 && !root.querySelector('img, hr, video, audio, iframe, table');
    }

    function updatePlaceholder() {
        editor.classList.toggle('zss-empty', isEditorEmpty(editor));
    }

    function blockAncestor(node) {
        for (let element = node.nodeType === Node.ELEMENT_NODE ? node : node.parentElement;
             element && element !== editor; element = element.parentElement) {
            if (BLOCK_TAGS.has(element.tagName)) { return element; }
        }
        return editor;
    }

    // The run of non-whitespace text immediately before the caret, within the current line.
    function tokenBeforeCaret() {
        const range = rangeInEditor();
        if (!range || !range.collapsed) { return ''; }
        const before = range.cloneRange();
        const block = blockAncestor(range.startContainer);
        before.setStart(block, 0);
        // Line breaks and images separate words but add nothing to toString(), so start after the last one.
        for (const separator of block.querySelectorAll('br, img')) {
            if (before.intersectsNode(separator)) { before.setStartAfter(separator); }
        }
        const match = tail(before.toString(), 200).match(/(\S+)$/u);
        return match ? match[1] : '';
    }

    function postContent(isFromSetHTML = false) {
        clearTimeout(contentTimer);
        contentTimer = 0;
        post({
            type: 'content',
            html: getHTML(false),
            text: editor.innerText,
            token: tokenBeforeCaret(),
            generation,
            isFromSetHTML,
        });
    }

    function contentChanged() {
        updatePlaceholder();
        clearTimeout(contentTimer);
        // Coalesce fast typing; serializing a long document on every keystroke is wasteful.
        contentTimer = setTimeout(() => postContent(false), 120);
        scheduleState();
    }

    function effectiveBackgroundColor(element) {
        for (let node = element; node && node !== editor; node = node.parentElement) {
            const color = getComputedStyle(node).backgroundColor;
            if (color && color !== 'transparent' && color !== 'rgba(0, 0, 0, 0)') { return color; }
        }
        return '';
    }

    function computeState() {
        const element = elementAtSelection();
        const anchor = anchorAtSelection();
        const range = rangeInEditor();
        const style = element ? getComputedStyle(element) : null;
        const q = (command) => { try { return document.queryCommandState(command); } catch { return false; } };
        return {
            bold: q('bold'),
            italic: q('italic'),
            underline: q('underline'),
            strikethrough: q('strikeThrough'),
            subscript: q('subscript'),
            superscript: q('superscript'),
            orderedList: q('insertOrderedList'),
            unorderedList: q('insertUnorderedList'),
            alignment: q('justifyCenter') ? 'center' : q('justifyRight') ? 'right' : q('justifyFull') ? 'justify' : 'left',
            block: (document.queryCommandValue('formatBlock') || '').toLowerCase(),
            textColor: style ? style.color : '',
            backgroundColor: element ? effectiveBackgroundColor(element) : '',
            fontFamily: style ? style.fontFamily : '',
            link: anchor ? { href: anchor.getAttribute('href') || '', title: anchor.getAttribute('title') || '' } : null,
            image: selectedImage && editor.contains(selectedImage) ? { src: selectedImage.getAttribute('src') || '', alt: selectedImage.getAttribute('alt') || '' } : null,
            selectedText: range ? head(range.toString(), 2048) : '',
            canUndo: document.queryCommandEnabled('undo'),
            canRedo: document.queryCommandEnabled('redo'),
        };
    }

    function postState() {
        stateTimer = 0;
        const state = computeState();
        const json = JSON.stringify(state);
        if (json === lastStateJSON) { return; }
        lastStateJSON = json;
        post({ type: 'state', state });
    }

    function scheduleState() {
        // A timer rather than requestAnimationFrame: rAF is paused while the page is off screen.
        if (!stateTimer) { stateTimer = setTimeout(postState, 16); }
    }

    function selectImage(image) {
        if (selectedImage === image) { return; }
        selectedImage?.classList.remove('zss-selected');
        if (selectedImage && selectedImage.classList.length === 0) { selectedImage.removeAttribute('class'); }
        selectedImage = image;
        selectedImage?.classList.add('zss-selected');
        scheduleState();
    }

    // MARK: - Serialization

    function cleanClone() {
        const clone = editor.cloneNode(true);
        for (const element of clone.querySelectorAll('.zss-selected')) {
            element.classList.remove('zss-selected');
            if (element.classList.length === 0) { element.removeAttribute('class'); }
        }
        return clone;
    }

    function escapeText(text) {
        const span = document.createElement('span');
        span.textContent = text;
        return span.innerHTML;
    }

    function isBlock(node) {
        return node.nodeType === Node.ELEMENT_NODE && BLOCK_TAGS.has(node.tagName);
    }

    function inlineHTML(node) {
        switch (node.nodeType) {
        case Node.ELEMENT_NODE: return node.outerHTML;
        case Node.TEXT_NODE: return escapeText(node.data);
        case Node.COMMENT_NODE: return `<!--${node.data}-->`;
        default: return '';
        }
    }

    // Puts every block-level element on its own indented line. Inline content is kept
    // exactly as serialized, so formatting never changes how the document renders.
    function prettyPrint(root) {
        const lines = [];

        function emitChildren(parent, depth) {
            const indent = '  '.repeat(depth);
            let run = '';
            const flush = () => {
                const trimmed = run.trim();
                if (trimmed) { lines.push(indent + trimmed); }
                run = '';
            };
            for (const child of parent.childNodes) {
                if (isBlock(child)) {
                    flush();
                    emitBlock(child, depth);
                } else {
                    run += inlineHTML(child);
                }
            }
            flush();
        }

        function emitBlock(element, depth) {
            const indent = '  '.repeat(depth);
            const hasBlockChildren = element.tagName !== 'PRE' && Array.from(element.childNodes).some(isBlock);
            if (!hasBlockChildren) {
                lines.push(indent + element.outerHTML);
                return;
            }
            const shell = element.cloneNode(false).outerHTML;
            const closeIndex = shell.lastIndexOf('</');
            lines.push(indent + shell.slice(0, closeIndex));
            emitChildren(element, depth + 1);
            lines.push(indent + shell.slice(closeIndex));
        }

        emitChildren(root, 0);
        return lines.join('\n');
    }

    function getHTML(pretty) {
        const clone = cleanClone();
        if (isEditorEmpty(clone)) { return ''; }
        return pretty ? prettyPrint(clone) : clone.innerHTML;
    }

    // MARK: - Commands

    function afterCommand() {
        saveSelection();
        contentChanged();
    }

    function exec(command, value) {
        restoreSelection();
        document.execCommand(command, false, value ?? null);
        afterCommand();
    }

    function execWithCSS(command, value) {
        restoreSelection();
        document.execCommand('styleWithCSS', false, true);
        document.execCommand(command, false, value);
        document.execCommand('styleWithCSS', false, false);
        afterCommand();
    }

    function toggleBlock(tag) {
        restoreSelection();
        const current = (document.queryCommandValue('formatBlock') || '').toLowerCase();
        const target = current === tag && tag !== 'p' ? 'p' : tag;
        document.execCommand('formatBlock', false, `<${target}>`);
        afterCommand();
    }

    function insertHTML(html) {
        exec('insertHTML', html);
    }

    function setLink(href, title) {
        restoreSelection();
        const existing = anchorAtSelection();
        if (existing) {
            existing.setAttribute('href', href);
            if (title) { existing.setAttribute('title', title); } else { existing.removeAttribute('title'); }
            afterCommand();
            return;
        }
        const range = rangeInEditor();
        if (range && !range.collapsed) {
            document.execCommand('createLink', false, href);
            const created = anchorAtSelection();
            if (created && title) { created.setAttribute('title', title); }
        } else {
            const anchor = document.createElement('a');
            anchor.setAttribute('href', href);
            if (title) { anchor.setAttribute('title', title); }
            anchor.textContent = title || href;
            document.execCommand('insertHTML', false, anchor.outerHTML);
        }
        afterCommand();
    }

    function removeLink() {
        restoreSelection();
        const anchor = anchorAtSelection();
        if (!anchor) { return; }
        const selection = window.getSelection();
        const range = document.createRange();
        range.selectNodeContents(anchor);
        selection.removeAllRanges();
        selection.addRange(range);
        document.execCommand('unlink', false, null);
        selection.collapseToEnd();
        afterCommand();
    }

    function setImage(src, alt) {
        if (selectedImage && editor.contains(selectedImage)) {
            selectedImage.setAttribute('src', src);
            if (alt) { selectedImage.setAttribute('alt', alt); } else { selectedImage.removeAttribute('alt'); }
            contentChanged();
            return;
        }
        const image = document.createElement('img');
        image.setAttribute('src', src);
        if (alt) { image.setAttribute('alt', alt); }
        insertHTML(image.outerHTML);
    }

    // Replaces the @mention or #hashtag being typed before the caret. The token is read again
    // here rather than passed in, because the user may have typed since native last saw it.
    function replaceTokenBeforeCaret(html) {
        restoreSelection();
        const selection = window.getSelection();
        selection.collapseToEnd();
        const token = tokenBeforeCaret();
        if (!/^[#@][\p{L}\p{M}\p{N}_]+$/u.test(token)) { return; }
        // selection.modify moves by user-perceived characters, so count graphemes, not UTF-16 units.
        const length = Array.from(new Intl.Segmenter().segment(token)).length;
        for (let i = 0; i < length; i += 1) { selection.modify('extend', 'backward', 'character'); }
        document.execCommand('insertHTML', false, html);
        afterCommand();
    }

    // MARK: - Events

    document.addEventListener('selectionchange', () => {
        if (rangeInEditor()) {
            saveSelection();
            scheduleState();
        }
    });

    editor.addEventListener('input', contentChanged);
    // Typing or moving with the keyboard means the user has left a tapped image.
    editor.addEventListener('keydown', () => selectImage(null));
    editor.addEventListener('focus', () => post({ type: 'focus', isFocused: true }));
    editor.addEventListener('blur', () => post({ type: 'focus', isFocused: false }));
    editor.addEventListener('click', (event) => {
        selectImage(event.target instanceof HTMLImageElement ? event.target : null);
    });

    // MARK: - API

    window.zss = {
        setHTML(html, newGeneration) {
            generation = newGeneration ?? generation;
            selectImage(null);
            savedRange = null;
            editor.innerHTML = html;
            updatePlaceholder();
            postContent(true);
            scheduleState();
        },
        getHTML,
        getText: () => editor.innerText,
        insertHTML,
        exec,
        execWithCSS,
        toggleBlock,
        setLink,
        removeLink,
        setImage,
        replaceTokenBeforeCaret,
        focus(atEnd) {
            editor.focus({ preventScroll: true });
            if (atEnd || !savedRange) { placeCaretAtEnd(); } else { restoreSelection(); }
        },
        blur: () => editor.blur(),
        setPlaceholder(text) {
            editor.dataset.placeholder = text;
            updatePlaceholder();
        },
        setCustomCSS(css) {
            document.getElementById('zss-custom').textContent = css;
        },
        state: computeState,
    };

    updatePlaceholder();
})();
