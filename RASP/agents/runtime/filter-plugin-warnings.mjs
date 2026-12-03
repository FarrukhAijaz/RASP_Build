import fs from 'node:fs';
import { Transform } from 'node:stream';
import { StringDecoder } from 'node:string_decoder';
import { pathToFileURL } from 'node:url';

const policy = JSON.parse(fs.readFileSync(new URL('./plugin-warning-policy.json', import.meta.url), 'utf8'));
const blockPattern = new RegExp(policy.pattern, 'gm');
const titlePattern = /^[\t \[\x08]*Warning: Failed to register requirement link type "(?:intland_codebeamer_rmi|codebeamer_rmi)"\.[\t \r]*(?:\n|$)/;

export function filterPluginWarnings(text) {
  return text.replace(blockPattern, '');
}

export class PluginWarningFilter extends Transform {
  constructor() {
    super();
    this.decoder = new StringDecoder('utf8');
    this.buffer = '';
    this.pending = '';
    this.continuation = false;
  }

  line(text) {
    if (this.continuation) {
      this.push(text);
      this.continuation = false;
      return;
    }
    if (this.pending) {
      const previous = this.pending;
      this.pending = '';
      if (filterPluginWarnings(previous + text) === '') return;
      this.push(previous);
    }
    if (titlePattern.test(text)) this.pending = text;
    else this.push(text);
  }

  consume(text) {
    this.buffer += text;
    let end;
    while ((end = this.buffer.indexOf('\n')) !== -1) {
      this.line(this.buffer.slice(0, end + 1));
      this.buffer = this.buffer.slice(end + 1);
    }
    if (this.buffer.length > 65536) {
      this.push(this.pending + this.buffer);
      this.pending = '';
      this.buffer = '';
      this.continuation = true;
    }
  }

  _transform(chunk, encoding, callback) {
    this.consume(this.decoder.write(chunk));
    callback();
  }

  _flush(callback) {
    this.consume(this.decoder.end());
    if (this.buffer) this.line(this.buffer);
    if (this.pending) this.push(this.pending);
    callback();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const filter = new PluginWarningFilter();
  filter.on('error', error => { process.stderr.write(`Warning filter failed: ${error.message}\n`); process.exitCode = 1; });
  process.stdin.pipe(filter).pipe(process.stdout);
}
